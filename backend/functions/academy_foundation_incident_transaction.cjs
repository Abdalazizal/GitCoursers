'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const L=require('./academy_foundation_incident_logic.cjs');
const G=require('./academy_foundation_governance_policy.cjs');
const N=require('./academy_foundation_incident_notifications.cjs');
const eventRef=(db,id,revision)=>db.collection(`foundation_incidents/${id}/history`).doc(String(revision));
async function createIncident({db,auth,input,now=Date.now,timestamp}){
 const actor=assertRoot(auth),plan=L.validateCreate(input,auth),ref=db.collection('foundation_incidents').doc(),audit=db.collection('foundation_audit').doc(),time=now();
 return db.runTransaction(async tx=>{const policy=plan.type==='decision'?G.fromSnapshot(await tx.get(G.ref(db))):null;if(policy?.approvalStageUids?.some(g=>g.uids.every(uid=>uid===actor)))throw Error('invalid_incident_stage_creator_conflict');const row={...plan,...(policy?{requiredApprovals:policy.approvalStages,governancePolicyRevision:policy.revision,...(policy.approvalStageUids?{approvalStageUids:policy.approvalStageUids}:{})}:{}),status:'open',revision:1,createdAtMs:time,updatedAtMs:time,createdBy:actor,updatedBy:actor,lastReason:null,resolvedAtMs:null};tx.create(ref,row);tx.create(eventRef(db,ref.id,1),L.historyEvent('created',row,actor,time,null,null));tx.create(audit,{actor,action:'institutional_incident_created',target:ref.id,revision:1,type:row.type,severity:row.severity,createdAt:timestamp()});return {incident:L.publicRow(ref.id,row,time)};});
}
async function transitionIncident({db,auth,input,now=Date.now,timestamp,lookupApprover}){
 const actor=assertRoot(auth),plan=L.validateTransition(input,auth),ref=db.collection('foundation_incidents').doc(plan.id),audit=db.collection('foundation_audit').doc();
 return db.runTransaction(async tx=>{const snap=await tx.get(ref);if(!snap.exists)throw Error('invalid_incident_id');const before=snap.data(),time=now(),next=L.nextIncident(before,plan,actor,time);
 if(before.type==='decision'&&plan.status==='resolved'&&lookupApprover){for(const approval of next.approvals){const user=await lookupApprover(approval.actor);if(!user||user.uid!==approval.actor||user.disabled||user.emailVerified!==true||user.customClaims?.platformRoot!==true)throw Error('invalid_incident_approver_inactive');}}
 tx.set(ref,next);tx.create(eventRef(db,ref.id,next.revision),L.historyEvent('transition',next,actor,time,plan.reason,before));tx.create(audit,{actor,action:'institutional_incident_transition',target:ref.id,revision:next.revision,before:before.status,after:next.status,reason:plan.reason,createdAt:timestamp()});return {incident:L.publicRow(ref.id,next,time)};});
}
async function updateIncidentPlan({db,auth,input,now=Date.now,timestamp,lookupOwner}){
 const actor=assertRoot(auth),plan=L.validatePlan(input,auth,now());
 if(plan.ownerUid!==null)L.assertEligibleOwner(plan.ownerUid,await lookupOwner(plan.ownerUid));
 const ref=db.collection('foundation_incidents').doc(plan.id),audit=db.collection('foundation_audit').doc();
 return db.runTransaction(async tx=>{const snap=await tx.get(ref);if(!snap.exists)throw Error('invalid_incident_id');
  const before=snap.data(),time=now();L.validatePlan(input,auth,time);const next=L.nextPlan(before,plan,actor,time);
  tx.set(ref,next);tx.create(eventRef(db,ref.id,next.revision),L.historyEvent('planning',next,actor,time,plan.reason,before));
  tx.create(audit,{actor,action:'institutional_incident_planning',target:ref.id,revision:next.revision,before:L.planning(before),after:L.planning(next),reason:plan.reason,createdAt:timestamp()});
  return {incident:L.publicRow(ref.id,next,time)};
 });
}
async function reviewIncident({db,auth,input,now=Date.now,timestamp}){
 const actor=assertRoot(auth),plan=L.validateReviewAction(input,auth),ref=db.collection('foundation_incidents').doc(plan.id),audit=db.collection('foundation_audit').doc();
 return db.runTransaction(async tx=>{const snap=await tx.get(ref);if(!snap.exists)throw Error('invalid_incident_id');
 const before=snap.data(),time=now(),next=L.nextReviewAction(before,plan,actor,time);
 tx.set(ref,next);if(plan.action==='escalate')N.appendEscalation(tx,db,ref.id,next,timestamp);tx.create(eventRef(db,ref.id,next.revision),L.historyEvent(plan.action,next,actor,time,plan.reason,before));
 tx.create(audit,{actor,action:`institutional_incident_${plan.action}`,target:ref.id,revision:next.revision,before:L.reviewDetails(before),after:L.reviewDetails(next),reason:plan.reason,createdAt:timestamp()});
 return {incident:L.publicRow(ref.id,next,time)};});
}
// Explicit reassignment cannot reduce the required approval count or preserve old approvals.
async function reassignDecisionStages({db,auth,input,now=Date.now,timestamp,lookupOwner}){
 const actor=assertRoot(auth);
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==4||!['id','expectedRevision','approvalStageUids','reason'].every(k=>Object.hasOwn(input,k)))throw Error('invalid_incident_input');
 const plan=L.validateReviewAction({id:input.id,expectedRevision:input.expectedRevision,action:'approve',reason:input.reason},auth);
 const ref=db.collection('foundation_incidents').doc(plan.id),audit=db.collection('foundation_audit').doc();
 return db.runTransaction(async tx=>{const snap=await tx.get(ref);if(!snap.exists)throw Error('invalid_incident_id');const before=snap.data();
  if(before.type!=='decision'||!['open','in_review'].includes(before.status)||before.revision!==plan.expectedRevision||before.revision>=Number.MAX_SAFE_INTEGER)throw Error('invalid_incident_conflict');
  const groups=G.stageUids(input.approvalStageUids,L.requiredApprovals(before));
  if(groups.some(g=>g.uids.every(uid=>uid===before.createdBy)))throw Error('invalid_incident_stage_creator_conflict');
  if(JSON.stringify(groups)===JSON.stringify(before.approvalStageUids))throw Error('invalid_incident_no_change');
  for(const uid of groups.flatMap(g=>g.uids))G.assertLive(uid,await lookupOwner(uid));
  const time=now(),next={...before,approvalStageUids:groups,approvals:[],status:'open',revision:before.revision+1,updatedAtMs:time,updatedBy:actor,lastReason:plan.reason};
  tx.set(ref,next);tx.create(eventRef(db,ref.id,next.revision),L.historyEvent('stages_reassigned',next,actor,time,plan.reason,before));
  tx.create(audit,{actor,action:'institutional_decision_stages_reassigned',target:ref.id,revision:next.revision,before:L.reviewDetails(before),after:L.reviewDetails(next),reason:plan.reason,createdAt:timestamp()});return {incident:L.publicRow(ref.id,next,time)};
 });
}
module.exports={createIncident,transitionIncident,updateIncidentPlan,reviewIncident,reassignDecisionStages};
