'use strict';
const J=require('./academy_wallet_audit_jobs.cjs');
const P=require('./academy_wallet_self_audit_policy.cjs');
const V=require('./academy_wallet_verified_balance.cjs');
const L=require('./academy_training_assignments_logic.cjs');
function publicJob(j,policy){if(!j)return null;const studentControlled=policy.enabled&&j.studentInitiated===true&&j.automatic!==true&&j.studentPolicyRevision===policy.revision;return {status:j.status,processed:j.computed.revision,total:j.baseline.revision,studentControlled,...(studentControlled&&j.status==='running'?{expectedDigest:j.digest}:{}),matches:j.matches,expiresAtMs:j.startedAtMs+J.TTL};}
async function read({db,auth,input,now=Date.now()}){
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==2||input.action!=='get'||!Object.hasOwn(input,'institutionId'))throw Error('invalid_wallet_self_audit_request');
 const inst=L.identifier(input.institutionId,L.INST);L.member(auth,inst,['student']);
 return db.runTransaction(async tx=>{const root=db.collection('institutions').doc(inst),policy=await P.read(tx,root),s=await V.state({tx,root,uid:auth.uid,now});const job=s.job?J.view(s.job):null;return {scope:'private_wallet_self_audit',policy,status:s.status,revision:s.revision,job:publicJob(job,policy)};});
}
async function run(args){
 if(args.input?.action==='get')return read(args);
 const {input}=args;
 await J.selfStep(args);
 return read({...args,input:{institutionId:input.institutionId,action:'get'}});
}
module.exports={read,run,publicJob};
