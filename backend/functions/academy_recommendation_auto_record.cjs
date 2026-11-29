'use strict';
const C=require('./academy_recommendation_auto_contract.cjs'),W=require('./academy_recommendation_walk_contract.cjs');
const {exact,integer}=require('./academy_enterprise_report_query.cjs'),{digest}=require('./academy_report_archive_contract.cjs');
const seal=body=>({...body,digest:digest(body)});
function validate(r,inst,uid){if(!exact(r,['schema','institutionId','studentUid','jobId','revision','enabled','policyRevision','nextRunMs','failures','outcome','actor','digest'])||r.schema!==1||r.institutionId!==inst||r.studentUid!==uid||!integer(r.revision)||r.revision<1||typeof r.enabled!=='boolean'||!integer(r.policyRevision)||!integer(r.nextRunMs)||!integer(r.failures)||r.failures>C.MAX_FAILURES||!['queued','advanced','paused','failed','finished','ineligible','policy_paused','stale'].includes(r.outcome)||r.actor?.uid!==uid||digest(C.actor(r.actor,inst))!==digest(r.actor))throw Error('invalid_recommendation_auto_record');W.jobId(r.jobId);const {digest:hash,...body}=r;if(digest(body)!==hash)throw Error('invalid_recommendation_auto_digest');return r;}
// Firestore map field order is not guaranteed. Compare canonical actor shape.
function initial(inst,auth,job,revision,at,policyRevision){return seal({schema:1,institutionId:inst,studentUid:auth.uid,jobId:job.id,revision,policyRevision,enabled:true,nextRunMs:at,failures:0,outcome:'queued',actor:C.actor(auth,inst)});}
function transition(row,fields){const {digest,...body}=row;return seal({...body,...fields,revision:body.revision+1});}
function success(row,next,at){const active=next.status==='scanning'&&next.expiresAtMs>at;return transition(row,{enabled:active,nextRunMs:at+C.DELAY,failures:0,outcome:active?'advanced':'finished'});}
function failure(row,at,outcome){const failures=Math.min(C.MAX_FAILURES,row.failures+1);return transition(row,{enabled:outcome==='failed'&&failures<C.MAX_FAILURES,nextRunMs:at+C.RETRY,failures,outcome});}
function publicRow(r){return r?{jobId:r.jobId,revision:r.revision,enabled:r.enabled,nextRunMs:r.nextRunMs,failures:r.failures,outcome:r.outcome}:null;}
module.exports={seal,validate,initial,transition,success,failure,publicRow};
