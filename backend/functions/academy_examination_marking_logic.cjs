'use strict';
/** Grade review models only; drafts are NOT official grades. */
const E=require('./academy_examination_logic.cjs');
const validUid=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(x);
function markBatch(exam,submissions,activeEnrollmentUids){
 if(exam.status!=='approved')throw new Error('exam_not_approved');
 if(!Array.isArray(submissions)||!submissions.length||submissions.length>200)
   throw new Error('invalid_mark_batch');
 if(!(activeEnrollmentUids instanceof Set))throw new Error('enrollment_evidence_required');
 const seen=new Set(),results=[];
 for(const x of submissions){
  if(!validUid(x?.studentUid)||seen.has(x.studentUid))throw new Error('duplicate_or_invalid_student');
  if(!activeEnrollmentUids.has(x.studentUid))throw new Error('student_not_enrolled');
  seen.add(x.studentUid);
  const grade=E.gradePolicy(exam,x.marks);
  results.push({studentUid:x.studentUid,...grade,verifiedEnrollment:true});
 }
 return {examId:exam.examId,rows:results.sort((a,b)=>a.studentUid.localeCompare(b.studentUid)),
   official:false,requiresIndependentApproval:true};
}
function appealPlan({auth,exam,studentUid,original,reason,expectedRevision}){
 if(!auth?.uid||auth.uid!==studentUid||!validUid(studentUid))throw new Error('permission_denied');
 if(exam.status!=='approved'||!original||original.studentUid!==studentUid||
   original.examId!==exam.examId||original.status!=='approved')throw new Error('no_approved_result');
 if(typeof reason!=='string'||reason.trim().length<15||reason.length>2000)throw new Error('appeal_reason_required');
 if(!Number.isSafeInteger(expectedRevision)||expectedRevision!==original.revision)throw new Error('revision_conflict');
 return {examId:exam.examId,studentUid,reason:reason.trim(),referenceRevision:expectedRevision,
  status:'submitted',reviewerUid:null,decisionReason:null};
}
function appealDecision({auth,appeal,action,reason}){
 if(!['accept_for_recheck','reject'].includes(action))throw new Error('invalid_appeal_decision');
 if(!auth?.uid||!['manager','admin'].includes(auth.token?.role)||
  auth.uid===appeal.studentUid||appeal.status!=='submitted')throw new Error('permission_denied');
 if(typeof reason!=='string'||reason.trim().length<12||reason.length>2000)throw new Error('appeal_decision_reason_required');
 return {...appeal,status:action==='reject'?'rejected':'recheck_required',reviewerUid:auth.uid,
  decisionReason:reason.trim(),note:'No grade update without separate official correction approval'};
}
function gradeSummary(results,minStudents=5){
 if(!Array.isArray(results))throw new Error('invalid_results');
 const valid=results.filter(r=>r?.official===true&&r?.status==='approved'&&
   Number.isFinite(r.percent)&&r.percent>=0&&r.percent<=100&&validUid(r.studentUid));
 const unique=new Set(valid.map(r=>r.studentUid));
 if(unique.size<minStudents)return {suppressed:true,reason:'small_group'};
 return {suppressed:false,students:unique.size,records:valid.length,
   avgPercent:Number((valid.reduce((s,r)=>s+r.percent,0)/valid.length).toFixed(2))};
}
module.exports={markBatch,appealPlan,appealDecision,gradeSummary};
