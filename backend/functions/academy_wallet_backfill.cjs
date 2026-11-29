'use strict';
const InstitutionPolicy=require('./academy_institution_participation_policy.cjs');
// Reconcile historical, currently verifiable training participation, never official grades.
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const Q=require('./academy_practice_quizzes_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const W=require('./academy_participation_wallet.cjs');
const Reconciliation=require('./academy_wallet_verified_balance.cjs');
const MAX_EVENTS=require('./academy_wallet_audit_jobs.cjs').MAX;
const hash=v=>createHash('sha256').update(JSON.stringify(v)).digest('hex');
const SCOPE='verified_lesson_participation_backfill';
function request(input){
 const keys=['institutionId','courseId','cohortId','lessonId','action','previewDigest'];
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k))||!['preview','claim'].includes(input.action)|| (input.action==='preview'?input.previewDigest!==null:typeof input.previewDigest!=='string'||! /^[a-f0-9]{64}$/.test(input.previewDigest)))throw Error('invalid_wallet_backfill_request');
 return {...input,institutionId:L.identifier(input.institutionId,L.INST),courseId:L.identifier(input.courseId),cohortId:L.identifier(input.cohortId),lessonId:L.identifier(input.lessonId)};
}
async function run({db,auth,input,now=Date.now(),timestamp,administrator=null,guard=null}){
 const p=request(input);L.member(auth,p.institutionId,['student']);
 // Administrator is supplied only by trusted server batch code, never request data.
 const actor=administrator===null?auth.uid:require('./academy_foundation_admin_logic.cjs').assertRoot(administrator.auth);
 if(administrator!==null&&(typeof administrator.reason!=='string'||administrator.reason.trim().length<12||administrator.reason.length>500||/[\x00-\x1f\x7f]/.test(administrator.reason)))throw Error('invalid_wallet_backfill_reason');
 if(!Number.isSafeInteger(now)||now<1)throw Error('invalid_wallet_backfill_clock');
 const ctx=T.context(db,p.institutionId),qc=P.context(db,p.institutionId),root=ctx.root,uid=auth.uid;
 return db.runTransaction(async tx=>{
  if(guard!==null){if(administrator===null)throw Error('invalid_wallet_backfill_guard');await guard(tx);}
  const anc=await T.ancestry(tx,root,p.institutionId,p.lessonId);
  if(anc.course.recordId!==p.courseId)throw Error('invalid_wallet_backfill_course');
  const {proof}=await T.learner(tx,ctx,auth,anc,p.cohortId);
  const assignments=await tx.get(ctx.assignments.where('lessonId','==',p.lessonId).limit(41));
  const quizzes=await tx.get(qc.quizzes.where('lessonId','==',p.lessonId).limit(26));
  if(assignments.size>40||quizzes.size>25)throw Error('invalid_wallet_backfill_limit');
  const policyState=await InstitutionPolicy.state(tx,db,root),policy=policyState.effective;
  const {profile,events}=W.refs(root,uid),head=await tx.get(profile);
  const before=head.exists?W.validateProfile(head.data(),root.id,uid):{institutionId:root.id,studentUid:uid,points:0,assignmentCount:0,quizCount:0,revision:0};
  const integrity=await Reconciliation.inspect({tx,root,uid,now});
  if(!integrity.report.matches)throw Error('wallet_profile_integrity_failed');
  const pending=[];let already=0,excluded=0;
  for(const [kind,docs] of [['assignment',assignments.docs],['quiz',quizzes.docs]]){
   for(const doc of docs){
    const item=kind==='assignment'?L.expectAssignment(doc.data(),doc.id,root.id):Q.expectQuiz(doc.data(),doc.id,root.id);
    if(item.lessonId!==p.lessonId)throw Error('invalid_wallet_backfill_lesson');
    if(kind==='assignment')await T.verifyEvent(tx,ctx.audit,doc.id,item);else await P.checkReceipt(tx,qc.audit,doc.id,item);
    if(item.status!=='published')continue;
    const result=kind==='assignment'?await T.submissionRow(tx,ctx,doc.id,uid):await P.attemptRow(tx,qc,doc.id,uid);
    const row=result.row;if(!row)continue;
    if(row.lessonId!==p.lessonId||row.cohortId!==p.cohortId||row.enrollmentRecordId!==proof.enrollmentRecordId){excluded++;continue;}
    if(kind==='assignment'&&!['submitted','returned','reviewed'].includes(row.status))throw Error('invalid_wallet_backfill_evidence');
    const ref=events.doc(hash([kind,doc.id])),prior=await tx.get(ref);
    if(prior.exists){const r=W.validateEvent(prior.data(),ref.id,root.id,uid);if(!head.exists||r.walletRevision>before.revision||r.points>before.points||r.courseId!==p.courseId||r.lessonId!==p.lessonId)throw Error('wallet_profile_integrity_failed');already++;continue;}
    pending.push({ref,kind,activityId:doc.id,evidenceId:kind==='assignment'?result.id:result.aid,evidenceRevision:row.revision});
   }
  }
  pending.sort((a,b)=>a.kind.localeCompare(b.kind)||a.activityId.localeCompare(b.activityId));
  const previewDigest=hash([root.id,uid,p.courseId,p.cohortId,p.lessonId,proof.enrollmentRecordId,integrity.report.previewDigest,before.revision,before.points,policy.revision,policy.pointsPerActivity,policyState.digest,pending.map(({kind,activityId,evidenceId,evidenceRevision})=>[kind,activityId,evidenceId,evidenceRevision])]);
  const report={scope:SCOPE,previewDigest,eligible:pending.length,already,excluded,pointsPerActivity:policy.pointsPerActivity,points:pending.length*policy.pointsPerActivity,policyRevision:policy.revision,claimed:0,remainingCapacity:MAX_EVENTS-before.revision,canClaim:before.revision+pending.length<=MAX_EVENTS};
  if(p.action==='preview')return report;
  if(previewDigest!==p.previewDigest)throw Error('invalid_wallet_backfill_conflict');
  if(!pending.length)return report;
  if(before.revision+pending.length>MAX_EVENTS)throw Error('invalid_wallet_backfill_limit');
  const next={...before};const rows=[];
  for(const item of pending){next.points+=policy.pointsPerActivity;next.revision++;next[item.kind==='assignment'?'assignmentCount':'quizCount']++;
   const row={institutionId:root.id,studentUid:uid,kind:item.kind,activityId:item.activityId,courseId:p.courseId,lessonId:p.lessonId,evidenceId:item.evidenceId,evidenceRevision:item.evidenceRevision,points:policy.pointsPerActivity,policyRevision:policy.revision,...(policyState.source==='institution'?{policySource:'institution'}:{}),walletRevision:next.revision,awardedAtMs:now,origin:'verified_backfill'};
   W.validateEvent(row,item.ref.id,root.id,uid);rows.push([item.ref,row]);}
  W.validateProfile(next,root.id,uid);
  if(guard!==null)await guard(tx);
  if(head.exists)tx.set(profile,{...next,updatedAt:timestamp()});else tx.create(profile,{...next,updatedAt:timestamp()});
  for(const [ref,row] of rows)tx.create(ref,{...row,createdAt:timestamp()});
  tx.create(db.collection('foundation_audit').doc(),{actor,action:'participation_wallet_backfill',...(administrator===null?{}:{studentUid:uid,administrative:true,reason:administrator.reason.trim(),createdAtMs:now}),institutionId:root.id,courseId:p.courseId,lessonId:p.lessonId,cohortId:p.cohortId,previewDigest,beforeRevision:before.revision,afterRevision:next.revision,points:report.points,policyRevision:policy.revision,createdAt:timestamp()});
  return {...report,claimed:pending.length};
 });
}
module.exports={SCOPE,request,run};
