'use strict';
// Reconcile only aggregates against complete, existing immutable participation receipts.
const {createHash}=require('node:crypto');
const W=require('./academy_participation_wallet.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const MAX_EVENTS=2000;
const num=n=>Number.isSafeInteger(n)&&n>=0;
const digest=value=>createHash('sha256').update(JSON.stringify(value)).digest('hex');
function request(input,mode){
 const keys=mode==='repair'?['institutionId','studentUid','previewDigest','reason']:mode==='admin'?['institutionId','studentUid']:['institutionId'];
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k)))throw Error('invalid_wallet_reconciliation_request');
 const institutionId=L.identifier(input.institutionId,L.INST);
 if(mode!=='student'&&(typeof input.studentUid!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(input.studentUid)||/^__.*__$/.test(input.studentUid)))throw Error('invalid_wallet_reconciliation_student');
 if(mode==='repair'&&(!/^[a-f0-9]{64}$/.test(input.previewDigest??'')||typeof input.reason!=='string'||input.reason.trim().length<5||input.reason.trim().length>500))throw Error('invalid_wallet_reconciliation_request');
 return {...input,institutionId};
}
async function inspect({tx,root,uid}){
 const {profile,events}=W.refs(root,uid),head=await tx.get(profile),inst=root.id;
 // Unordered query also detects receipts missing the revision field (orderBy would omit them).
 const snap=await tx.get(events.limit(MAX_EVENTS+1));
 if(snap.size>MAX_EVENTS)throw Error('invalid_wallet_reconciliation_limit');
 const raw=head.exists?head.data():{institutionId:inst,studentUid:uid,points:0,assignmentCount:0,quizCount:0,revision:0};
 if(raw.institutionId!==inst||raw.studentUid!==uid||!num(raw.revision)||!num(raw.points)||!num(raw.assignmentCount)||!num(raw.quizCount)||(!head.exists&&snap.size!==0)||raw.revision!==snap.size)throw Error('invalid_wallet_reconciliation_history');
 const receipts=snap.docs.map(d=>W.validateEvent(d.data(),d.id,inst,uid)).sort((a,b)=>a.walletRevision-b.walletRevision);
 const stored={points:raw.points,assignmentCount:raw.assignmentCount,quizCount:raw.quizCount,revision:raw.revision};
 const computed={points:0,assignmentCount:0,quizCount:0,revision:receipts.length};const courses=new Map();
 for(const [i,r] of receipts.entries()){
  if(r.walletRevision!==i+1)throw Error('invalid_wallet_reconciliation_history');
  const key=r.kind==='assignment'?'assignmentCount':'quizCount';computed[key]++;computed.points+=r.points;
  const c=courses.get(r.courseId)||{courseId:r.courseId,points:0,assignmentCount:0,quizCount:0};c[key]++;c.points+=r.points;courses.set(r.courseId,c);
 }
 const matches=Object.keys(computed).every(k=>computed[k]===stored[k]);
 // No evidence content, names or other accounts in the output.
 const previewDigest=digest([inst,uid,stored,receipts.map(r=>[r.walletRevision,r.kind,r.activityId,r.courseId,r.lessonId,r.evidenceId,r.evidenceRevision,r.points,r.policyRevision,r.awardedAtMs,...(r.policySource?[r.policySource]:[])])]);
 return {profile,exists:head.exists,raw,report:{scope:receipts.length<=500?'complete_receipt_aggregate_max_500':'complete_receipt_aggregate_max_2000',maxEvents:MAX_EVENTS,stored,computed,matches,previewDigest,courses:[...courses.values()].sort((a,b)=>b.points-a.points||a.courseId.localeCompare(b.courseId)),checkedEvents:receipts.length}};
}
async function studentAudit({db,auth,input}){
 const p=request(input,'student');L.member(auth,p.institutionId,['student']);
 return db.runTransaction(async tx=>(await inspect({tx,root:db.collection('institutions').doc(p.institutionId),uid:auth.uid})).report);
}
async function adminAudit({db,auth,input,lookupStudent,repair=false,timestamp}){
 const actor=assertRoot(auth),p=request(input,repair?'repair':'admin');
 const target=await lookupStudent(p.studentUid);
 if(!target||target.uid!==p.studentUid||target.disabled||target.emailVerified!==true||target.customClaims?.role!=='student'||target.customClaims?.institutionId!==p.institutionId)throw Error('invalid_wallet_reconciliation_student');
 return db.runTransaction(async tx=>{
  const v=await inspect({tx,root:db.collection('institutions').doc(p.institutionId),uid:p.studentUid});
  if(!repair)return v.report;
  if(v.report.previewDigest!==p.previewDigest)throw Error('invalid_wallet_reconciliation_conflict');
  if(v.report.matches)return {...v.report,repaired:false};
  if(!v.exists)throw Error('invalid_wallet_reconciliation_history');
  const next={...v.raw,...v.report.computed};W.validateProfile(next,p.institutionId,p.studentUid);
  tx.set(v.profile,{...next,updatedAt:timestamp()});
  tx.create(db.collection('foundation_audit').doc(),{actor,action:'participation_wallet_aggregate_reconciled',target:v.profile.id,institutionId:p.institutionId,studentUid:p.studentUid,before:v.report.stored,after:v.report.computed,previewDigest:p.previewDigest,reason:p.reason.trim(),createdAt:timestamp()});
  return {...v.report,repaired:true};
 });
}
module.exports={MAX_EVENTS,request,inspect,studentAudit,adminAudit};
