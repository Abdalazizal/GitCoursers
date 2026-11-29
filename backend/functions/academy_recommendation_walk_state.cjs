'use strict';
const {randomBytes}=require('node:crypto'),{digest}=require('./academy_report_archive_contract.cjs');
const C=require('./academy_recommendation_walk_contract.cjs'),T=require('./academy_recommendation_walk_tree.cjs');
const {exact,integer}=require('./academy_enterprise_report_query.cjs');
const initialCounts=()=>({steps:0,directoryPages:0,lessonPages:0,lessons:0,courseContexts:0,unavailable:0});
const seal=body=>({...body,digest:digest(body)});
function create(inst,uid,now){return seal({schema:1,id:'j_'+randomBytes(16).toString('hex'),institutionId:inst,studentUid:uid,revision:1,startedAtMs:now,expiresAtMs:now+C.TTL,status:'scanning',tree:T.empty(),counts:initialCounts()});}
function validate(r,inst,uid){if(!exact(r,['schema','id','institutionId','studentUid','revision','startedAtMs','expiresAtMs','status','tree','counts','digest'])||r.schema!==1||r.institutionId!==inst||r.studentUid!==uid||!integer(r.revision)||r.revision<1||!integer(r.startedAtMs)||!integer(r.expiresAtMs)||r.expiresAtMs!==r.startedAtMs+C.TTL||!['scanning','complete','cancelled','capped'].includes(r.status)||!exact(r.counts,Object.keys(initialCounts()))||!Object.values(r.counts).every(integer)||r.counts.steps>C.MAX_STEPS||r.counts.directoryPages+r.counts.lessonPages>r.counts.steps||r.counts.lessons>2*r.counts.lessonPages||r.counts.courseContexts>r.counts.lessonPages||r.counts.unavailable>r.counts.steps)throw Error('invalid_walk_state');C.jobId(r.id);T.validate(r.tree);const {digest:hash,...body}=r;if(digest(body)!==hash)throw Error('invalid_walk_digest');return r;}
function publicRow(r,now){return r?{id:r.id,revision:r.revision,status:r.status==='scanning'&&r.expiresAtMs<=now?'expired':r.status,startedAtMs:r.startedAtMs,expiresAtMs:r.expiresAtMs,counts:r.counts}:null;}
module.exports={seal,create,validate,publicRow};
