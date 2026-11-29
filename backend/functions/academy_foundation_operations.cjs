'use strict';
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const L=require('./academy_foundation_operations_logic.cjs');
const Policy=require('./academy_foundation_policy.cjs');
exports.foundationSaveParticipationPolicy=callable(async(data,auth)=>Policy.savePolicy({db:getFirestore(),auth,input:data,timestamp:()=>FieldValue.serverTimestamp()}));
const {commitConfig}=require('./academy_foundation_config_transaction.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
function callable(fn){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 try{await verifyLiveAuth(req.auth);return await fn(req.data||{},req.auth);}catch(e){
  if(e instanceof HttpsError)throw e;
  const msg=String(e?.message||'');
  if(/^(invalid_|foundation_)/.test(msg))throw new HttpsError('permission-denied',msg);
  console.error('foundation operations failed',msg);
  throw new HttpsError('internal','foundation_operation_failed');
 }
});}
exports.foundationPublishRelease=callable(async(data,auth)=>commitConfig({db:getFirestore(),auth,input:data,kind:'release',timestamp:()=>FieldValue.serverTimestamp()}));
exports.foundationGetRelease=callable(async(data,auth)=>{
 assertRoot(auth);
 const channel=data.channel||'stable';
 if(!['stable','beta','internal'].includes(channel))throw Error('invalid_release_channel');
 const snap=await getFirestore().collection('foundation_releases').doc(channel).get();
 return {release:snap.exists?snap.data():null};
});
exports.foundationConfigureIntegration=callable(async(data,auth)=>commitConfig({db:getFirestore(),auth,input:data,kind:'integration',timestamp:()=>FieldValue.serverTimestamp()}));
exports.foundationListIntegrations=callable(async(_data,auth)=>{
 assertRoot(auth);
 const snap=await getFirestore().collection('foundation_integrations').limit(100).get();
 return {integrations:snap.docs.map(d=>({service:d.id,enabled:d.data().enabled===true,endpoint:d.data().endpoint||'',revision:d.data().revision??0}))};
});
exports.foundationOperationsPage=callable(async(data,auth)=>{
 assertRoot(auth);
 const {limit,cursor,status}=L.validatePage(data);
 const collection=getFirestore().collection('foundation_operations');
 let q=(status?collection.where('status','==',status):collection).orderBy('createdAtMs','desc').limit(limit+1);
 if(cursor){const snap=await collection.doc(cursor).get();if(!snap.exists)throw Error('invalid_page_cursor');L.validateCursorRecord(snap.data(),status);q=q.startAfter(snap);}
 const result=await q.get(),docs=result.docs.slice(0,limit);
 return {operations:docs.map(d=>L.sanitizeOperation({...d.data(),id:d.id})),nextCursor:result.size>limit?docs.at(-1).id:null};
});
// Reconciliation is read-only: an operator must explicitly review ambiguous Auth/Firestore states.
exports.foundationInspectOperation=callable(async(data,auth)=>{
 const id=L.validateOperation(data,auth);
 const snap=await getFirestore().collection('foundation_operations').doc(id).get();
 if(!snap.exists)throw Error('invalid_operation_id');
 const op=snap.data(),plan=L.inspectionPlan(op);
 if(plan.source==='settings'){
  // Settings restore commits the values, completed journal and audit in one Firestore batch.
  // A failed or pending journal cannot be treated as successfully reconciled.
  const backup=await getFirestore().collection('foundation_settings_backups').doc(plan.snapshotId).get();
  const exists=backup.exists;
  return {operation:L.sanitizeOperation({id:snap.id,...op}),
   observed:{snapshotExists:exists},expected:{snapshotExists:true},
   matches:exists&&op.status==='completed',requiresReview:!exists||op.status!=='completed',
   note:'settings_restore_journal_review_only'};
 }
 let user;
 try{user=await getAuth().getUser(plan.targetUid);}catch(e){
  if(e?.code==='auth/user-not-found')return {operation:L.sanitizeOperation({id:snap.id,...op}),
   observed:{userMissing:true},expected:plan.expected,matches:false,requiresReview:true};
  throw e;
 }
 const observed=plan.expected.role!==undefined
  ?{role:user.customClaims?.role||'student'}:{disabled:user.disabled};
 return {operation:L.sanitizeOperation({id:snap.id,...op}),observed,expected:plan.expected,
  ...L.compareInspection(plan.expected,observed,op.status)};
});
exports.foundationMonitorSummary=callable(async(_data,auth)=>{
 assertRoot(auth);
 const db=getFirestore();
 const policy=Policy.fromSnapshot(await Policy.ref(db).get());
 const now=Date.now(),cutoff=L.staleCutoff(now,policy.staleMinutes);
 const [pending,failed,integrations,completed,stale]=await Promise.all([
  db.collection('foundation_operations').where('status','==','pending').count().get(),
  db.collection('foundation_operations').where('status','==','failed').count().get(),
  db.collection('foundation_integrations').count().get(),
  db.collection('foundation_operations').where('status','==','completed').count().get(),
  db.collection('foundation_operations').where('status','==','pending').where('createdAtMs','<=',cutoff).count().get()]);
 return {pendingOperations:pending.data().count,failedOperations:failed.data().count,configuredIntegrations:integrations.data().count,completedOperations:completed.data().count,stalePendingOperations:stale.data().count,staleAfterMinutes:policy.staleMinutes,policy,generatedAtMs:now};
});
const Incidents=require('./academy_foundation_incident_transaction.cjs');
const IncidentLogic=require('./academy_foundation_incident_logic.cjs');
exports.foundationCreateIncident=callable(async(input,auth)=>Incidents.createIncident({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp()}));
exports.foundationTransitionIncident=callable(async(input,auth)=>Incidents.transitionIncident({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp(),lookupApprover:async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')return null;throw e;}}}));
const IncidentNotifications=require('./academy_foundation_incident_notifications.cjs');
exports.foundationGetIncident=callable(async(input,auth)=>{
 assertRoot(auth);if(Object.keys(input).length!==1||typeof input.id!=='string')throw Error('invalid_incident_id');
 const {cursor:id}=IncidentLogic.page({cursor:input.id});const snap=await getFirestore().collection('foundation_incidents').doc(id).get();
 if(!snap.exists)throw Error('invalid_incident_id');const policy=Governance.fromSnapshot(await Governance.ref(getFirestore()).get()),incident=IncidentLogic.publicRow(snap.id,snap.data());incident.riskScore=Governance.score(incident,policy);return {incident};
});
exports.foundationIncidentNotifications=callable(async(input,auth)=>IncidentNotifications.list({db:getFirestore(),auth,input}));
exports.foundationReadIncidentNotifications=callable(async(input,auth)=>IncidentNotifications.markManyRead({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp()}));
exports.foundationReadIncidentNotification=callable(async(input,auth)=>IncidentNotifications.markRead({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp()}));
const IncidentSearch=require('./academy_foundation_incident_search.cjs');
exports.foundationListIncidents=callable(async(input,auth)=>IncidentSearch.list({db:getFirestore(),auth,input}));

exports.foundationUpdateIncidentPlan=callable(async(input,auth)=>Incidents.updateIncidentPlan({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp(),lookupOwner:async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')throw Error('invalid_incident_owner');throw e;}}}));
exports.foundationIncidentHistory=callable(async(input,auth)=>{
 const {id,limit,beforeRevision}=IncidentLogic.historyPage(input,auth),ref=getFirestore().collection('foundation_incidents').doc(id);
 const incident=await ref.get();if(!incident.exists)throw Error('invalid_incident_id');
 const currentRevision=incident.data().revision;
 if(!Number.isSafeInteger(currentRevision)||currentRevision<1||(beforeRevision!==null&&beforeRevision>currentRevision))throw Error('invalid_incident_history_cursor');
 let q=ref.collection('history').orderBy('revision','desc');q=beforeRevision===null?q.startAt(currentRevision):q.startAfter(beforeRevision);
 const result=await q.limit(limit+1).get(),docs=result.docs.slice(0,limit);
 return {events:docs.map(d=>d.data()),nextBeforeRevision:result.size>limit?docs.at(-1).data().revision:null,currentRevision,scope:'history_since_v6152'};
});

exports.foundationReviewIncident=callable(async(input,auth)=>Incidents.reviewIncident({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp()}));
// Aggregate counts cover the whole register, not just loaded UI pages. Queries are not a transactional snapshot.
exports.foundationIncidentSummary=callable(async(_input,auth)=>{
 assertRoot(auth);const col=getFirestore().collection('foundation_incidents'),now=Date.now();
 const filters={total:col,open:col.where('status','==','open'),inReview:col.where('status','==','in_review'),resolved:col.where('status','==','resolved'),risks:col.where('type','==','risk'),decisions:col.where('type','==','decision'),incidents:col.where('type','==','incident')};
 const values=await Promise.all(Object.entries(filters).map(async([k,q])=>[k,(await q.count().get()).data().count]));
 return {...Object.fromEntries(values),generatedAtMs:now,scope:'whole_register_non_atomic_counts'};
});

const Governance=require('./academy_foundation_governance_policy.cjs');
exports.foundationGetIncidentGovernance=callable(async(_input,auth)=>{assertRoot(auth);return {policy:Governance.fromSnapshot(await Governance.ref(getFirestore()).get())};});
exports.foundationSaveIncidentGovernance=callable(async(input,auth)=>Governance.save({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp(),lookupOwner:async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')return null;throw e;}}}));
const AutoEscalation=require('./academy_foundation_auto_escalation.cjs');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {FieldPath}=require('firebase-admin/firestore');
exports.foundationAutoEscalation=onSchedule({schedule:'every 15 minutes',region:'us-central1',maxInstances:1,timeoutSeconds:540},async()=>{
 const result=await AutoEscalation.runBatch({db:getFirestore(),documentId:FieldPath.documentId(),timestamp:()=>FieldValue.serverTimestamp(),onError:(id,err)=>console.error('incident auto escalation failed',id,String(err?.message||''))});
 console.log('incident auto escalation summary',result);
});

const RiskAnalytics=require('./academy_foundation_risk_analytics.cjs');
exports.foundationRiskAnalytics=callable(async(input,auth)=>RiskAnalytics.analyze({db:getFirestore(),auth,input}));

const WalletReconciliation=require('./academy_wallet_reconciliation.cjs');
const lookupWalletStudent=async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')return null;throw e;}};
exports.foundationPreviewWalletReconciliation=callable(async(input,auth)=>WalletReconciliation.adminAudit({db:getFirestore(),auth,input,lookupStudent:lookupWalletStudent}));
exports.foundationRepairWalletAggregate=callable(async(input,auth)=>WalletReconciliation.adminAudit({db:getFirestore(),auth,input,lookupStudent:lookupWalletStudent,repair:true,timestamp:()=>FieldValue.serverTimestamp()}));
exports.foundationReadNextIncidentNotifications=callable(async(input,auth)=>IncidentNotifications.markNextRead({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp()}));

exports.foundationReassignDecisionStages=callable(async(input,auth)=>Incidents.reassignDecisionStages({db:getFirestore(),auth,input,timestamp:()=>FieldValue.serverTimestamp(),lookupOwner:async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')return null;throw e;}}}));
