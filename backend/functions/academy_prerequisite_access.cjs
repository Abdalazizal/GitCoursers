'use strict';
/** Trusted eligibility reader, usable inside existing verified student transactions.
 * A missing audit, stale completion, or corrupted source fails closed.
 */
const {createHash}=require('node:crypto');
const Logic=require('./academy_prerequisite_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const Q=require('./academy_training_assignments_transaction.cjs');
const Unit=require('./academy_unit_prerequisites.cjs');
const Skills=require('./academy_competencies_transaction.cjs');
const G=require('./academy_competencies_logic.cjs');
const Official=require('./academy_exam_official.cjs');
const Internal=require('./academy_internal_results_logic.cjs');
const Exam=require('./academy_exam_eligibility.cjs');
function exemptionId(policyId,uid,cohortId){
  return 'px_'+createHash('sha256').update(JSON.stringify([policyId,uid,cohortId])).digest('hex').slice(0,48);
}
async function audited(tx,root,row,auditName,receiptId){
  const doc=await tx.get(root.collection(auditName).doc(receiptId));
  if(!doc.exists||doc.data()?.digest!==L.digest(row)||doc.data()?.revision!==row.revision)
    throw Error('prerequisite_evidence_audit_failed');
}
async function policyRecord(tx,root,id,courseId){
  const snap=await tx.get(root.collection('academy_prerequisite_policies').doc(id));
  if(!snap.exists)return null;
  const p=Logic.verify(snap.data(),id,root.id,courseId);
  const receipt=await tx.get(root.collection('academy_prerequisite_audit').doc(`${id}_r${p.revision}`));
  if(!receipt.exists||receipt.data()?.revision!==p.revision||
    receipt.data()?.digest!==Logic.digest(p)||receipt.data()?.policyId!==id)
    throw Error('prerequisite_policy_audit_failed');
  return p;
}
async function policiesForTarget(tx,root,courseId,targetType,targetId){
  const snap=await tx.get(root.collection('academy_prerequisite_policies')
    .where('targetId','==',targetId).limit(101));
  if(snap.size>100)throw Error('prerequisite_policy_scan_limit');
  const all=[];
  for(const doc of snap.docs){
    const row=doc.data();
    if(row.courseId!==courseId||row.targetType!==targetType)continue;
    all.push(await policyRecord(tx,root,doc.id,courseId));
  }
  return all;
}
async function activePolicy(tx,root,courseId,targetType,targetId,cohortId){
  const candidates=(await policiesForTarget(tx,root,courseId,targetType,targetId))
    .filter(p=>p.status==='published'&&(!p.cohortId||p.cohortId===cohortId));
  const scoped=candidates.filter(p=>p.cohortId===cohortId&&p.cohortId);
  const general=candidates.filter(p=>!p.cohortId);
  if(scoped.length>1||general.length>1)throw Error('prerequisite_conflicting_policies');
  return scoped[0]||general[0]||null;
}
async function exemption(tx,root,policy,uid,cohortId,day){
  const id=exemptionId(policy.policyId,uid,cohortId);
  const snap=await tx.get(root.collection('academy_prerequisite_exemptions').doc(id));
  if(!snap.exists)return false;
  const row=snap.data();
  if(row.recordId!==id||row.policyId!==policy.policyId||row.courseId!==policy.courseId||
    row.studentUid!==uid||row.cohortId!==cohortId||row.institutionId!==root.id||
    !['submitted','approved','rejected','revoked'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1)throw Error('prerequisite_exemption_integrity_failed');
  const receipt=await tx.get(root.collection('academy_prerequisite_exemption_audit')
    .doc(`${id}_r${row.revision}`));
  if(!receipt.exists||receipt.data()?.digest!==Logic.digest(row))
    throw Error('prerequisite_exemption_audit_failed');
  return row.status==='approved'&&(!row.expiresOn||day<=row.expiresOn);
}
async function sourcePassed(tx,root,course,condition,uid,cohortId,proof){
  const {type,id,minScore}=condition;
  if(type==='certificate'||type==='equivalency'){
    return require('./academy_prerequisite_recognitions.cjs').isRecognized(
      tx,root,course.recordId,cohortId,uid,type,id,new Date());
  }
  if(type==='course'&&id!==course.recordId){
    const Prior=require('./academy_course_progress_transaction.cjs');
    const Completion=require('./academy_lesson_completion_transaction.cjs');
    const T=require('./academy_training_assignments_transaction.cjs');
    const H=require('./academy_lesson_completion_logic.cjs');
    const anc=await Prior.courseAncestry(tx,root,root.id,id);
    const current=await Prior.courseAncestry(tx,root,root.id,course.recordId);
    if(anc.department.recordId!==current.department.recordId)return false;
    let previousProof;
    try{previousProof=(await T.learner(tx,{root},
      {uid,token:{institutionId:root.id,role:'student',email_verified:true}},
      anc,cohortId,{readOnlyEligibilityPreview:true})).proof;}
    catch(e){if(['program_admission_required','active_course_enrollment_required']
      .includes(e.message))return false;throw e;}
    const recordId=H.entryId('course',id,null,cohortId,
      previousProof.enrollmentRecordId,uid);
    const snap=await tx.get(root.collection('academy_course_completions').doc(recordId));
    if(!snap.exists)return false;
    const row=H.checkRecord(snap.data(),recordId,root.id,'course');
    await audited(tx,root,row,'academy_course_completion_audit',`${recordId}_r${row.revision}`);
    if(row.status!=='approved'||row.studentUid!==uid||row.cohortId!==cohortId||
      row.courseId!==id||row.courseRevision!==anc.course.revision||
      row.enrollmentRecordId!==previousProof.enrollmentRecordId)return false;
    if(row.batchVersion===1){
      // Large source courses have independently audited per-page completion.
      // Re-check both live epoch receipts; never trust a historic batch alone.
      const B=require('./academy_completion_batch_logic.cjs');
      const catalog=await B.getEpoch(tx,root,id);
      const learner=await B.getEpoch(tx,root,id,recordId);
      return row.catalogEpoch===catalog&&row.studentEpoch===learner&&
        Number.isSafeInteger(row.lessonCount)&&row.lessonCount>100;
    }
    const collections={lessons:root.collection('academy_lesson_completions'),
      lessonAudit:root.collection('academy_lesson_completion_audit')};
    const verified=await Completion.evaluateCourse(tx,collections,root,anc,uid,
      cohortId,previousProof);
    return verified.allApproved&&verified.lessonSetDigest===row.lessonSetDigest;
  }
  if(type==='lesson'||type==='course'){
    const isLesson=type==='lesson';
    const sourceId=isLesson?id:course.recordId;
    if(!isLesson&&id!==course.recordId)return false;
    let source=null;
    if(isLesson){const snap=await tx.get(root.collection('academy_catalog').doc(id));
      source=snap.exists?snap.data():null;
      if(!source||source.recordId!==id||source.parentId!==course.recordId||
        source.type!=='lesson'||source.status!=='published'||source.institutionId!==root.id)
        return false;}
    const recordId=H.entryId(type,course.recordId,isLesson?id:null,cohortId,
      proof.enrollmentRecordId,uid);
    const snap=await tx.get(root.collection(isLesson?'academy_lesson_completions':
      'academy_course_completions').doc(recordId));
    if(!snap.exists)return false;
    const row=H.checkRecord(snap.data(),recordId,root.id,type);
    await audited(tx,root,row,isLesson?'academy_lesson_completion_audit':
      'academy_course_completion_audit',`${recordId}_r${row.revision}`);
    return row.status==='approved'&&row.studentUid===uid&&row.cohortId===cohortId&&
      row.enrollmentRecordId===proof.enrollmentRecordId&&
      row.courseId===course.recordId&&row.courseRevision===course.revision&&
      (!isLesson||row.lessonId===id&&row.lessonRevision===source.revision);
  }
  if(type==='unit'){
    if(!Array.isArray(course.outline)||!course.outline.some(u=>u.id===id))return false;
    return Unit.hasCompletedUnit(tx,root,course,id,uid,cohortId,proof);
  }
  if(type==='quiz'){
    const quiz=await P.quizRow(tx,P.context({collection:()=>root},root.id),id);
    if(quiz.status!=='published')return false;
    const lesson=await tx.get(root.collection('academy_catalog').doc(quiz.lessonId));
    if(!lesson.exists||lesson.data()?.parentId!==course.recordId||
      lesson.data()?.status!=='published')return false;
    const attempt=(await P.attemptRow(tx,P.context({collection:()=>root},root.id),id,uid)).row;
    return !!attempt&&attempt.enrollmentRecordId===proof.enrollmentRecordId&&
      attempt.cohortId===cohortId&&attempt.bestPercentage>=minScore;
  }
  if(type==='assignment'){
    const ctx={root,assignments:root.collection('academy_training_assignments'),
      submissions:root.collection('academy_training_submissions'),
      audit:root.collection('academy_training_assignment_audit'),
      submissionAudit:root.collection('academy_training_submission_audit')};
    const a=await Q.assignmentRow(tx,ctx,id);
    if(a.status!=='published')return false;
    const l=await tx.get(root.collection('academy_catalog').doc(a.lessonId));
    if(!l.exists||l.data()?.parentId!==course.recordId||l.data()?.status!=='published')return false;
    const {row}=await Q.submissionRow(tx,ctx,id,uid);
    return !!row&&row.status==='reviewed'&&row.cohortId===cohortId&&
      row.enrollmentRecordId===proof.enrollmentRecordId;
  }
  if(type==='competency'){
    // Mastery of one skill is not enough if its independently published
    // prerequisite competencies are not mastered themselves. Read all evidence
    // from audited quiz attempts for the SAME current enrollment.
    const visited=new Set(),stack=new Set();
    async function mastered(skillId,depth){
      if(depth>8||stack.has(skillId))throw Error('competency_prerequisite_cycle');
      if(visited.has(skillId))return true;
      stack.add(skillId);
      const skill=await Skills.record(tx,Skills.context({collection:()=>root},root.id),
        skillId,root.id,course.recordId);
      if(!skill||skill.status!=='published')return false;
      const scores=[];
      for(const quizId of skill.quizIds){
        const quiz=await P.quizRow(tx,P.context({collection:()=>root},root.id),quizId);
        if(quiz.status!=='published'||!skill.lessonIds.includes(quiz.lessonId))return false;
        const {row}=await P.attemptRow(tx,P.context({collection:()=>root},root.id),quizId,uid);
        if(row&&row.cohortId===cohortId&&row.enrollmentRecordId===proof.enrollmentRecordId)
          scores.push({quizId,bestPercentage:row.bestPercentage});
      }
      if(!G.mastery(skill,scores).mastered)return false;
      for(const prerequisiteId of skill.prerequisiteIds){
        if(!await mastered(prerequisiteId,depth+1))return false;
      }
      stack.delete(skillId);visited.add(skillId);return true;
    }
    return mastered(id,0);
  }
  if(type==='official_exam'){
    const exam=await Exam.readExam({tx,root,examId:id,institutionId:root.id});
    // The official exam's courseId is a track identifier, not the academy course.
    const prog=await tx.get(root.collection('academy_catalog').doc(course.parentId));
    const program=prog.exists?prog.data():null;
    if(!program||program.type!=='program'||program.status!=='published'||
      program.recordId!==course.parentId||program.institutionId!==root.id||
      exam.status!=='approved'||exam.cohortId!==cohortId||
      exam.courseId!==program.parentId)return false;
    const recordId=Official.officialId(id,uid);
    const snap=await tx.get(root.collection('academy_official_results').doc(recordId));
    if(!snap.exists)return false;
    const row=snap.data();
    if(row.recordId!==recordId||row.studentUid!==uid||row.examId!==id||
      row.institutionId!==root.id||row.current?.active!==true||
      !Number.isSafeInteger(row.current.percent))return false;
    const audit=await tx.get(root.collection('academy_official_audit').doc(
      `${recordId}_r${row.current.approvalRevision}`));
    Internal.assertApprovedProvenance({institutionId:root.id,recordId,row,
      audit:audit.exists?audit.data():null});
    return row.current.percent>=minScore;
  }
  throw Error('unsupported_prerequisite_condition');
}
async function evaluateTarget(tx,root,course,targetType,targetId,uid,cohortId,proof,now=new Date()){
  const policy=await activePolicy(tx,root,course.recordId,targetType,targetId,cohortId);
  if(!policy)return {allowed:true,reason:'no_active_policy',missing:[]};
  const day=now.toISOString().slice(0,10);
  if(policy.startOn&&day<policy.startOn||policy.endOn&&day>policy.endOn)
    return Logic.evaluate(policy,[],day,false);
  const waived=await exemption(tx,root,policy,uid,cohortId,day);
  if(waived)return Logic.evaluate(policy,[],day,true);
  const verified=[];
  for(const c of policy.conditions)verified.push(await sourcePassed(
    tx,root,course,c,uid,cohortId,proof));
  return Logic.evaluate(policy,verified,day,false);
}
async function assertLesson(tx,root,course,lesson,uid,cohortId,proof){
  const result=await evaluateTarget(tx,root,course,'lesson',lesson.recordId,uid,cohortId,proof);
  if(!result.allowed)throw Error('institutional_prerequisite_not_completed');
  return result;
}
module.exports={policyRecord,policiesForTarget,activePolicy,evaluateTarget,assertLesson,
  exemption,exemptionId,sourcePassed};
