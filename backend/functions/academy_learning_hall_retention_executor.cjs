'use strict';
// Storage-agnostic, fail-closed retention executor. Adapter operations must be durable.
const {createHash}=require('node:crypto');
const {validatePolicy,decide}=require('./academy_learning_hall_retention_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const MAX_BATCH=100;
function validateRequest(request){
 if(!request||typeof request!=='object'||Array.isArray(request)||Object.keys(request).some(k=>!['institutionId','category','mode','approvalId','limit'].includes(k)))throw Error('invalid_retention_request');
 if(typeof request.institutionId!=='string'||!ID.test(request.institutionId)||!['dry_run','execute'].includes(request.mode)||!Number.isSafeInteger(request.limit)||request.limit<1||request.limit>MAX_BATCH)throw Error('invalid_retention_request');
 if(request.mode==='execute'&&(typeof request.approvalId!=='string'||!ID.test(request.approvalId)))throw Error('retention_approval_required');
 if(request.mode==='dry_run'&&request.approvalId!==undefined)throw Error('invalid_retention_request');
 return request;
}
function fingerprint(r,policy){return createHash('sha256').update(JSON.stringify([r.institutionId,r.category,policy.policyVersion,policy.retentionDays,policy.legalHold,policy.deleteAfterExpiry])).digest('hex');}
async function runRetention({request,policy,adapter,nowMs=Date.now()}){
 validateRequest(request);validatePolicy(policy);
 if(request.category!==policy.category)throw Error('retention_category_mismatch');
 if(!Number.isSafeInteger(nowMs)||nowMs<0)throw Error('invalid_retention_time');
 for(const method of ['listCandidates','readCurrent','appendAudit','deleteIfVersion'])if(typeof adapter?.[method]!=='function')throw Error('retention_adapter_incomplete');
 const policyFingerprint=fingerprint(request,policy);
 if(request.mode==='execute'){
  if(typeof adapter.verifyApproval!=='function'||await adapter.verifyApproval({approvalId:request.approvalId,institutionId:request.institutionId,category:request.category,policyFingerprint,nowMs})!==true)throw Error('retention_approval_invalid');
 }
 const candidates=await adapter.listCandidates({institutionId:request.institutionId,category:request.category,limit:request.limit});
 if(!Array.isArray(candidates)||candidates.length>request.limit)throw Error('retention_candidates_invalid');
 const seen=new Set(),result={mode:request.mode,policyFingerprint,examined:0,eligible:0,deleted:0,retained:0,review:0,conflicts:0};
 for(const candidate of candidates){
  if(!candidate||typeof candidate.id!=='string'||!ID.test(candidate.id)||seen.has(candidate.id))throw Error('retention_candidates_invalid');
  seen.add(candidate.id);result.examined++;
  // Never trust the list snapshot: re-read current record before decision.
  const record=await adapter.readCurrent({institutionId:request.institutionId,category:request.category,id:candidate.id});
  if(!record||record.institutionId!==request.institutionId||record.category!==request.category){result.review++;continue;}
  const decision=decide(record,policy,nowMs);
  if(decision.action==='retain'){result.retained++;continue;}
  if(decision.action!=='eligible_for_review'){result.review++;continue;}
  result.eligible++;
  if(request.mode==='dry_run')continue;
  if(typeof record.version!=='string'||!ID.test(record.version)){result.review++;continue;}
  const audit={institutionId:request.institutionId,category:request.category,id:candidate.id,version:record.version,approvalId:request.approvalId,policyFingerprint,reason:decision.reason,requestedAtMs:nowMs};
  // Audit intent MUST persist before deletion. A failed audit aborts deletion.
  const receipt=await adapter.appendAudit(audit);
  if(!receipt||typeof receipt.id!=='string'||!ID.test(receipt.id))throw Error('retention_audit_not_durable');
  // Adapter MUST atomically re-check version, legal hold and retention before delete.
  const deleted=await adapter.deleteIfVersion({institutionId:request.institutionId,category:request.category,id:candidate.id,version:record.version,policy,nowMs,auditReceiptId:receipt.id});
  if(deleted===true)result.deleted++;
  else if(deleted===false)result.conflicts++;
  else throw Error('retention_delete_result_invalid');
 }
 return result;
}
module.exports={validateRequest,fingerprint,runRetention};
