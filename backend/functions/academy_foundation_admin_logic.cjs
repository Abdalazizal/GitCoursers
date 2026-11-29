'use strict';
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const KEY=/^[a-z][A-Za-z0-9_]{1,63}$/;
const ROLES=new Set(['student','teacher','admin']);
const APPROVAL_TTL_MS=30*60*1000;
function assertRoot(auth){
  if(!auth || !auth.uid || auth.token?.email_verified !== true || auth.token?.platformRoot !== true)
    throw new Error('foundation_root_required');
  return auth.uid;
}
function assertId(uid){if(typeof uid!=='string'||!UID.test(uid))throw new Error('invalid_uid');return uid;}
function roleChange(input,actor){
  assertRoot(actor);assertId(input?.uid);
  if(input.uid===actor.uid)throw new Error('self_role_change_forbidden');
  if(!ROLES.has(input.role))throw new Error('invalid_role');
  if(input.role==='admin' && (!input.approvalTicket || !/^SHCA-[A-Za-z0-9-]{8,80}$/.test(input.approvalTicket)))
    throw new Error('admin_approval_ticket_required');
  return {uid:input.uid,role:input.role,approvalTicket:input.approvalTicket||null};
}
function accountChange(input,actor){
  assertRoot(actor);assertId(input?.uid);
  if(input.uid===actor.uid)throw new Error('self_account_change_forbidden');
  if(typeof input.disabled!=='boolean')throw new Error('invalid_disabled');
  return {uid:input.uid,disabled:input.disabled};
}
const SETTINGS={registrationEnabled:'boolean',maintenanceMode:'boolean',supportEmail:'string',privacyPolicyVersion:'string'};
function validateSetting(key,value){
  if(typeof key!=='string'||!KEY.test(key)||!Object.hasOwn(SETTINGS,key))throw new Error('setting_not_allowed');
  if(typeof value!==SETTINGS[key] || (typeof value==='string'&&(value.length>160||/[\u0000-\u001f]/.test(value))))throw new Error('invalid_setting_value');
  return {key,value};
}
function sanitizeUser(user){return {uid:user.uid,email:user.email||null,emailVerified:!!user.emailVerified,
  disabled:!!user.disabled,role:user.customClaims?.role||'student',
  createdAt:user.metadata?.creationTime||null,lastSignInAt:user.metadata?.lastSignInTime||null};}
function validateApprovalRequest(input,actor){
  assertRoot(actor);assertId(input?.uid);
  if(input.uid===actor.uid)throw Error('self_role_change_forbidden');
  if(input.role!=='admin')throw Error('invalid_approval_role');
  const reason=String(input.reason||'').trim();
  if(reason.length<12||reason.length>500)throw Error('invalid_approval_reason');
  return {uid:input.uid,role:'admin',reason};
}
function assertApproval(record,{actorUid,targetUid,nowMs=Date.now()}={}){
  if(!record||record.status!=='approved'||record.targetUid!==targetUid||record.role!=='admin')
    throw Error('admin_approval_not_valid');
  if(!record.requestedBy||!record.approvedBy||record.requestedBy===record.approvedBy)
    throw Error('admin_independent_approval_required');
  if(record.approvedBy!==actorUid)throw Error('admin_approver_mismatch');
  if(!Number.isSafeInteger(record.expiresAtMs)||record.expiresAtMs<=nowMs)
    throw Error('admin_approval_expired');
  return true;
}
function validateAuditPage(input){
  const limit=Number.isInteger(input?.limit)?Math.min(100,Math.max(1,input.limit)):30;
  const cursor=input?.cursor;
  if(cursor!==undefined&&(typeof cursor!=='string'||!/^[A-Za-z0-9]{1,40}$/.test(cursor)))
    throw Error('invalid_audit_cursor');
  return {limit,cursor:cursor||null};
}
// Pending or approved, unexpired admin approvals for the root console. The
// requester cannot approve their own request; the approver later executes it.
function approvalQueue(rows,{actorUid,nowMs=Date.now()}={}){
  if(!Array.isArray(rows))throw Error('invalid_approval_rows');
  return rows.filter(r=>r&&/^SHCA-[a-f0-9]{32}$/.test(r.ticket||'')&&r.role==='admin'&&
      ['pending','approved'].includes(r.status)&&Number.isSafeInteger(r.expiresAtMs)&&r.expiresAtMs>nowMs)
    .map(r=>({ticket:r.ticket,targetUid:r.targetUid,role:r.role,status:r.status,
      reason:String(r.reason||'').slice(0,500),requestedBy:r.requestedBy,approvedBy:r.approvedBy||null,
      createdAtMs:r.createdAtMs,expiresAtMs:r.expiresAtMs,
      canApprove:r.status==='pending'&&r.requestedBy!==actorUid,
      canExecute:r.status==='approved'&&r.approvedBy===actorUid}))
    .sort((a,b)=>b.createdAtMs-a.createdAtMs);
}
module.exports={assertRoot,assertId,roleChange,accountChange,validateSetting,sanitizeUser,
  validateApprovalRequest,assertApproval,validateAuditPage,approvalQueue,APPROVAL_TTL_MS};

// Exact-match lookup avoids misleading local-only filtering in large academies.
function validateUserLookup(input){
 if(!input||typeof input!=='object'||Array.isArray(input))throw Error('invalid_user_lookup');
 const keys=Object.keys(input);
 if(keys.length!==1)throw Error('invalid_user_lookup');
 if(keys[0]==='uid')return {uid:assertId(input.uid)};
 if(keys[0]==='email'&&typeof input.email==='string'&&input.email.length<=254&&
    /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(input.email))return {email:input.email.trim().toLowerCase()};
 throw Error('invalid_user_lookup');
}
function validateSummaryPages(input){
 if(input===undefined||input===null)return 20;
 if(typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>k!=='maxPages'))throw Error('invalid_summary_request');
 const value=input.maxPages===undefined?20:input.maxPages;
 if(!Number.isInteger(value)||value<1||value>50)throw Error('invalid_summary_pages');
 return value;
}
module.exports.validateUserLookup=validateUserLookup;
module.exports.validateSummaryPages=validateSummaryPages;
