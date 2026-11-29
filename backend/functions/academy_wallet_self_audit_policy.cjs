'use strict';
// Opt-in per institution. Self-service is bounded separately from root auditing.
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const DEFAULT_MAX=10000,MIN=2001,MAX=20000,DAY=86400000;
const ref=root=>root.collection('academy_wallet_automation_policy').doc('student_audit');
const defaults=()=>({revision:0,enabled:false,maxEvents:DEFAULT_MAX});
const integer=(n,min,max)=>Number.isSafeInteger(n)&&n>=min&&n<=max;
const exact=(x,keys)=>x&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
function decode(s){if(!s.exists)return defaults();const r=s.data();if(!integer(r.revision,1,Number.MAX_SAFE_INTEGER)||typeof r.enabled!=='boolean'||!integer(r.maxEvents,MIN,MAX))throw Error('invalid_wallet_self_audit_policy');return {revision:r.revision,enabled:r.enabled,maxEvents:r.maxEvents};}
async function read(tx,root){return decode(await tx.get(ref(root)));}
function quotaRef(root,uid){return require('./academy_wallet_audit_jobs.cjs').refFor(root,uid).collection('student_control').doc('daily');}
function checkQuota(s,inst,uid,now){const day=Math.floor(now/DAY);if(!s.exists)return day;const q=s.data();if(q.institutionId!==inst||q.studentUid!==uid||!integer(q.day,0,day))throw Error('invalid_wallet_self_audit_quota');if(q.day===day)throw Error('invalid_wallet_self_audit_daily_limit');return day;}
async function run({db,auth,input,now=Date.now(),timestamp}){
 const actor=assertRoot(auth),action=input?.action;
 if(!['get','save'].includes(action)||!exact(input,action==='get'?['institutionId','action']:['institutionId','action','expectedRevision','enabled','maxEvents','reason'])||!integer(now,1,Number.MAX_SAFE_INTEGER))throw Error('invalid_wallet_self_audit_request');
 const root=db.collection('institutions').doc(L.identifier(input.institutionId,L.INST));
 if(action==='save'&&(!integer(input.expectedRevision,0,Number.MAX_SAFE_INTEGER)||typeof input.enabled!=='boolean'||!integer(input.maxEvents,MIN,MAX)||typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500||/[\x00-\x1f\x7f]/.test(input.reason)))throw Error('invalid_wallet_self_audit_request');
 return db.runTransaction(async tx=>{const before=await read(tx,root);if(action==='get')return {policy:before};if(before.revision!==input.expectedRevision||before.revision===Number.MAX_SAFE_INTEGER)throw Error('invalid_wallet_self_audit_conflict');if(before.enabled===input.enabled&&before.maxEvents===input.maxEvents)return {policy:before,changed:false};const next={revision:before.revision+1,enabled:input.enabled,maxEvents:input.maxEvents};tx.set(ref(root),{...next,updatedAtMs:now,updatedBy:actor});tx.create(db.collection('foundation_audit').doc(),{actor,action:'wallet_self_audit_policy_changed',institutionId:root.id,before,after:next,reason:input.reason.trim(),createdAt:timestamp()});return {policy:next,changed:true};});
}
module.exports={DEFAULT_MAX,MIN,MAX,DAY,read,decode,ref,quotaRef,checkQuota,run};
