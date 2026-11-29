'use strict';
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {randomBytes}=require('node:crypto');
async function startOperation(actorUid,kind,targetUid,requested){
 const id=randomBytes(16).toString('hex');
 const ref=getFirestore().collection('foundation_operations').doc(id);
 const now=Date.now();
 await ref.create({kind,targetUid,actorUid,status:'pending',createdAtMs:now,updatedAtMs:now,...requested});
 return ref;
}
async function finishOperation(ref,status,errorCode=null){
 await ref.update({status,errorCode,updatedAtMs:Date.now()});
}

const L=require('./academy_foundation_admin_logic.cjs');
const region='us-central1';
function callable(action){return onCall({region,enforceAppCheck:true,maxInstances:10},async req=>{
  try{await verifyLiveAuth(req.auth);return await action(req.data||{},req.auth);}catch(err){
    if(err instanceof HttpsError)throw err;
    const code=String(err?.message||'');
    if(/^(foundation_|invalid_|self_|admin_|setting_)/.test(code))throw new HttpsError('permission-denied',code);
    console.error('foundation admin operation failed',code);
    throw new HttpsError('internal','foundation_operation_failed');
  }
});}
async function audit(actor,action,target,detail={}){
  await getFirestore().collection('foundation_audit').add({actor,action,target,detail,
    createdAt:FieldValue.serverTimestamp()});
}
exports.foundationListUsers=callable(async(data,auth)=>{
  L.assertRoot(auth);
  const limit=Math.min(100,Math.max(1,Number.isInteger(data.limit)?data.limit:30));
  if(data.pageToken && (typeof data.pageToken!=='string'||data.pageToken.length>1024))throw Error('invalid_page_token');
  const result=await getAuth().listUsers(limit,data.pageToken||undefined);
  return {users:result.users.map(L.sanitizeUser),nextPageToken:result.pageToken||null};
});
// Two-person approval: requester and approver must be different verified platform roots.
exports.foundationRequestAdminApproval=callable(async(data,auth)=>{
  const plan=L.validateApprovalRequest(data,auth);
  const target=await getAuth().getUser(plan.uid);
  if(target.customClaims?.platformRoot)throw Error('foundation_protected_account');
  const ticket='SHCA-'+randomBytes(16).toString('hex');
  const now=Date.now();
  await getFirestore().collection('foundation_admin_approvals').doc(ticket).create({
    targetUid:plan.uid,role:plan.role,reason:plan.reason,requestedBy:auth.uid,
    status:'pending',createdAtMs:now,expiresAtMs:now+L.APPROVAL_TTL_MS});
  await audit(auth.uid,'admin_approval_requested',plan.uid,{ticket});
  return {ticket,expiresAtMs:now+L.APPROVAL_TTL_MS};
});
// Root console queue: the second root sees requests to approve; the approver
// sees what they may now execute with foundationSetRole.
exports.foundationListAdminApprovals=callable(async(_data,auth)=>{
  const uid=L.assertRoot(auth);
  const snap=await getFirestore().collection('foundation_admin_approvals')
    .orderBy('createdAtMs','desc').limit(100).get();
  return {approvals:L.approvalQueue(snap.docs.map(d=>({ticket:d.id,...d.data()})),{actorUid:uid})};
});
exports.foundationApproveAdminRole=callable(async(data,auth)=>{
  L.assertRoot(auth);
  const ticket=String(data.ticket||'');
  if(!/^SHCA-[a-f0-9]{32}$/.test(ticket))throw Error('invalid_approval_ticket');
  const ref=getFirestore().collection('foundation_admin_approvals').doc(ticket);
  const result=await getFirestore().runTransaction(async tx=>{
    const snap=await tx.get(ref);
    if(!snap.exists)throw Error('admin_approval_not_found');
    const value=snap.data();
    if(value.status!=='pending'||value.expiresAtMs<=Date.now())throw Error('admin_approval_expired_or_used');
    if(value.requestedBy===auth.uid)throw Error('admin_independent_approval_required');
    tx.update(ref,{status:'approved',approvedBy:auth.uid,approvedAtMs:Date.now()});
    return {uid:value.targetUid};
  });
  await audit(auth.uid,'admin_approval_approved',result.uid,{ticket});
  return {approved:true,ticket};
});
exports.foundationSetRole=callable(async(data,auth)=>{
  const plan=L.roleChange(data,auth);
  const target=await getAuth().getUser(plan.uid);
  if(target.customClaims?.platformRoot)throw Error('foundation_protected_account');
  const oldRole=target.customClaims?.role||null;
  let approvalRef=null;
  if(plan.role==='admin'){
    approvalRef=getFirestore().collection('foundation_admin_approvals').doc(plan.approvalTicket);
    await getFirestore().runTransaction(async tx=>{
      const snap=await tx.get(approvalRef);
      L.assertApproval(snap.exists?snap.data():null,{actorUid:auth.uid,targetUid:plan.uid});
      tx.update(approvalRef,{status:'executing',executedBy:auth.uid,executingAtMs:Date.now()});
    });
  }
  // Persist intent before changing Firebase Auth. The two systems are not atomic.
  const op=await startOperation(auth.uid,'role',plan.uid,{requestedRole:plan.role});
  await audit(auth.uid,'role_change_intent',plan.uid,{oldRole,newRole:plan.role,approvalTicket:plan.approvalTicket});
  try {
  // Never grant platformRoot through this endpoint; existing institutional claims remain intact.
  await getAuth().setCustomUserClaims(plan.uid,{...(target.customClaims||{}),role:plan.role});
  await getAuth().revokeRefreshTokens(plan.uid);
  if(approvalRef)await approvalRef.update({status:'consumed',consumedAtMs:Date.now()});
  await audit(auth.uid,'role_change',plan.uid,{oldRole,newRole:plan.role,approvalTicket:plan.approvalTicket});
  await finishOperation(op,'completed');
  return {updated:true,operationId:op.id};
  }catch(e){await finishOperation(op,'failed',String(e?.code||'operation_failed').slice(0,80));throw e;}
});
exports.foundationSetAccountDisabled=callable(async(data,auth)=>{
  const plan=L.accountChange(data,auth);
  const target=await getAuth().getUser(plan.uid);
  if(target.customClaims?.platformRoot)throw Error('foundation_protected_account');
  const op=await startOperation(auth.uid,'account',plan.uid,{requestedDisabled:plan.disabled});
  await audit(auth.uid,'account_change_intent',plan.uid,{disabled:plan.disabled});
  try {
  await getAuth().updateUser(plan.uid,{disabled:plan.disabled});
  if(plan.disabled)await getAuth().revokeRefreshTokens(plan.uid);
  await audit(auth.uid,'account_disabled_changed',plan.uid,{disabled:plan.disabled});
  await finishOperation(op,'completed');
  return {updated:true,operationId:op.id};
  }catch(e){await finishOperation(op,'failed',String(e?.code||'operation_failed').slice(0,80));throw e;}
});
exports.foundationSetSetting=callable(async(data,auth)=>{
  const uid=L.assertRoot(auth),plan=L.validateSetting(data.key,data.value),db=getFirestore();
  const ref=db.collection('foundation_settings').doc(plan.key),event=db.collection('foundation_audit').doc();
  await db.runTransaction(async tx=>{
    const prior=await tx.get(ref);
    tx.set(ref,{value:plan.value,updatedBy:uid,updatedAt:FieldValue.serverTimestamp()});
    tx.create(event,{actor:uid,action:'setting_changed',target:plan.key,
      detail:{previousExists:prior.exists,changed:!prior.exists||prior.data().value!==plan.value},
      createdAt:FieldValue.serverTimestamp()});
  });
  return {updated:true};
});
exports.foundationFindUser=callable(async(data,auth)=>{
  L.assertRoot(auth);
  const query=L.validateUserLookup(data);
  try{
    const user=query.uid?await getAuth().getUser(query.uid):await getAuth().getUserByEmail(query.email);
    return {found:true,user:L.sanitizeUser(user)};
  }catch(e){if(e?.code==='auth/user-not-found')return {found:false,user:null};throw e;}
});
exports.foundationGetSettings=callable(async(_data,auth)=>{
  L.assertRoot(auth);
  const snap=await getFirestore().collection('foundation_settings').get();
  const result={};for(const doc of snap.docs)if(Object.hasOwn({registrationEnabled:1,maintenanceMode:1,supportEmail:1,privacyPolicyVersion:1},doc.id))result[doc.id]=doc.data().value;
  return {settings:result};
});
exports.foundationAuditPage=callable(async(data,auth)=>{
  L.assertRoot(auth);
  const {limit,cursor}=L.validateAuditPage(data);
  let query=getFirestore().collection('foundation_audit').orderBy('createdAt','desc').limit(limit);
  if(cursor){
    const last=await getFirestore().collection('foundation_audit').doc(cursor).get();
    if(!last.exists)throw Error('invalid_audit_cursor');
    query=query.startAfter(last);
  }
  const snap=await query.get();
  return {events:snap.docs.map(d=>({id:d.id,...d.data(),createdAt:d.data().createdAt?.toDate?.()?.toISOString()||null})),
    nextCursor:snap.size===limit?snap.docs.at(-1).id:null};
});
exports.foundationRevokeUserSessions=callable(async(data,auth)=>{
  L.assertRoot(auth);L.assertId(data.uid);
  const target=await getAuth().getUser(data.uid);
  if(target.customClaims?.platformRoot&&data.uid!==auth.uid)throw Error('foundation_protected_account');
  await audit(auth.uid,'session_revocation_intent',data.uid);
  await getAuth().revokeRefreshTokens(data.uid);
  await audit(auth.uid,'sessions_revoked',data.uid);
  return {revoked:true,note:'Existing ID tokens may remain valid until expiry; clients must enforce revocation checks.'};
});
exports.foundationDashboardSummary=callable(async(data,auth)=>{
  L.assertRoot(auth);
  const maxPages=L.validateSummaryPages(data);
  const counts={student:0,teacher:0,admin:0,disabled:0,unverified:0};
  let token,scanned=0,pages=0;
  do{
    const result=await getAuth().listUsers(1000,token);
    for(const user of result.users){
      const role=user.customClaims?.role||'student';if(Object.hasOwn(counts,role))counts[role]++;
      if(user.disabled)counts.disabled++;if(!user.emailVerified)counts.unverified++;
    }
    scanned+=result.users.length;pages++;token=result.pageToken;
  }while(token&&pages<maxPages);
  return {counts,partial:!!token,scanned,pages,limitReached:!!token};
});
