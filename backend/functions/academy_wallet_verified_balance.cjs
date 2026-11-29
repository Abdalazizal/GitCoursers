'use strict';
// For large wallets, reuse a complete server-side scan only while its head is
// unchanged. Receipts are append-only in the application; this is not protection
// against out-of-band privileged writes which leave the wallet head unchanged.
const J=require('./academy_wallet_audit_jobs.cjs');
const W=require('./academy_participation_wallet.cjs');
const A=require('./academy_wallet_reconciliation.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Suffix=require('./academy_wallet_audit_suffix.cjs');
const keys=['points','assignmentCount','quizCount','revision'];
const totals=x=>Object.fromEntries(keys.map(k=>[k,x[k]]));
const equal=(a,b)=>keys.every(k=>a[k]===b[k]);
const validClock=n=>Number.isSafeInteger(n)&&n>0;
function assess(job,profile,exists,now){
 if(!job)return 'required';
 if(!validClock(now)||!validClock(job.startedAtMs)||!validClock(job.updatedAtMs)||job.updatedAtMs<job.startedAtMs||now<job.updatedAtMs||now-job.startedAtMs>=J.TTL)return 'expired';
 if(job.status==='running')return 'running';
 if(!['complete','repaired'].includes(job.status))return 'required';
 if(!exists||!job.baseline.exists||job.computed.revision!==job.baseline.revision||job.computed.revision!==profile.revision)return 'changed';
 const bits=Buffer.from(job.bits,'base64');
 // Check every revision, including the unused bits of the final byte.
 for(let i=0;i<bits.length;i++){
  const remaining=job.computed.revision-i*8,expected=remaining>=8?255:(1<<remaining)-1;
  if(bits[i]!==expected)return 'invalid';
 }
 if(job.status==='complete'&&!equal(job.baseline,job.computed))return 'needs_repair';
 if(!equal(profile,job.computed))return 'changed';
 return 'verified';
}
async function state({tx,root,uid,now=Date.now()}){
 if(!validClock(now))throw Error('invalid_wallet_verification_clock');
 const {profile}=W.refs(root,uid),head=await tx.get(profile),raw=head.exists?W.validateProfile(head.data(),root.id,uid):{points:0,assignmentCount:0,quizCount:0,revision:0};
 if(raw.revision<=A.MAX_EVENTS)return {status:'direct_check',revision:raw.revision,maxEvents:J.MAX,job:null,raw};
 if(raw.revision>J.MAX)return {status:'capacity',revision:raw.revision,maxEvents:J.MAX,job:null,raw};
 const snapshot=await tx.get(J.refFor(root,uid));
 let job;try{job=J.checked(snapshot,root.id,uid);}catch{return {status:'invalid',revision:raw.revision,maxEvents:J.MAX,job:null,raw};}
 let status=assess(job,raw,head.exists,now),suffix=null;
 if(status==='changed'&&job&&head.exists&&raw.revision>job.computed.revision&&assess(job,job.computed,true,now)==='verified'){
  suffix=await Suffix.check({tx,root,uid,job,profile:raw});if(suffix)status='verified';
 }
 return {status,revision:raw.revision,maxEvents:J.MAX,job,raw,suffix};
}
async function inspect({tx,root,uid,now=Date.now()}){
 const s=await state({tx,root,uid,now});
 if(s.status==='direct_check')return A.inspect({tx,root,uid});
 if(s.status!=='verified')throw Error('invalid_wallet_extended_audit_'+s.status);
 const computed=totals(s.suffix?.total??s.job.computed);
 return {report:{scope:'extended_receipt_audit_current_head',maxEvents:J.MAX,stored:computed,computed,matches:true,previewDigest:s.suffix?.digest??s.job.digest,checkedEvents:computed.revision,verifiedAtMs:s.job.updatedAtMs,...(s.suffix?{suffixChecked:s.suffix.checked}: {})}};
}
async function studentStatus({db,auth,input,now=Date.now()}){
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==1||!Object.hasOwn(input,'institutionId'))throw Error('invalid_wallet_verification_request');
 const inst=L.identifier(input.institutionId,L.INST);L.member(auth,inst,['student']);
 return db.runTransaction(async tx=>{
  const s=await state({tx,root:db.collection('institutions').doc(inst),uid:auth.uid,now});
  return {scope:'wallet_verification_status',status:s.status,revision:s.revision,directLimit:A.MAX_EVENTS,maxEvents:J.MAX,checkedEvents:s.job?.computed.revision??null,suffixChecked:s.suffix?.checked??0,suffixLimit:Suffix.LIMIT,expiresAtMs:s.job?s.job.startedAtMs+J.TTL:null};
 });
}
module.exports={assess,state,inspect,studentStatus};
