'use strict';
/** Read-only juxtaposition of verified formative evidence and independently
 * approved official exam records. Never combines scores or writes grade books.
 */
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const Skill=require('./academy_competencies_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const Enrol=require('./academy_training_assignments_transaction.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Exam=require('./academy_exam_eligibility.cjs');
const Official=require('./academy_exam_official.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
async function run({db,input,auth,now=()=>new Date()}){
  if(!input||input.action!=='officialFormativeCompare'||
    JSON.stringify(input).length>1500)throw Error('invalid_official_comparison_request');
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId),
    skillId=G.id(input.competencyId),cohortId=G.id(input.cohortId),
    examId=G.id(input.examId),role=L.member(auth,inst),
    studentUid=role==='student'?auth.uid:G.id(input.studentUid);
  if(role==='student'&&input.studentUid!=null&&input.studentUid!==auth.uid)
    throw Error('permission_denied');
  const root=db.collection('institutions').doc(inst);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    const skill=await Skill.record(tx,Skill.context(db,inst),skillId,inst,courseId);
    if(!skill||skill.status!=='published')throw Error('competency_not_published');
    const exam=await Exam.readExam({tx,root,examId,institutionId:inst});
    if(exam.courseId!==anc.track.recordId||exam.departmentId!==anc.department.recordId||
      exam.cohortId!==cohortId)throw Error('official_comparison_scope_mismatch');
    if(role==='student')await Exam.verifyStudentRegistration({tx,root,auth,exam,studentUid});
    else{
      await Cohort.permission(tx,root,anc,auth,'view');
      await Exam.assertExamStaff({tx,root,auth,exam,right:'view'});
    }
    // Independently verify current registration (and course prerequisites) before
    // returning this student's formative evidence. No cross-student analytics.
    if(!skill.lessonIds.length)throw Error('competency_lesson_unavailable');
    const firstSnap=await tx.get(root.collection('academy_catalog').doc(skill.lessonIds[0]));
    const first=firstSnap.exists?firstSnap.data():null;
    if(!first||first.status!=='published'||first.parentId!==courseId)
      throw Error('competency_lesson_unavailable');
    const enrollment=role==='student'
      ?(await Enrol.learner(tx,Enrol.context(db,inst),auth,{...anc,lesson:first},cohortId)).proof
      :await Proof.employeeProof(tx,root,auth,{...anc,lesson:first},cohortId,studentUid,
        role==='teacher'?'viewLesson':'approve');
    const verified=[];
    for(const quizId of skill.quizIds){
      const q=await P.quizRow(tx,P.context(db,inst),quizId);
      if(q.status!=='published'||!skill.lessonIds.includes(q.lessonId))
        throw Error('competency_quiz_changed');
      const attempted=(await P.attemptRow(tx,P.context(db,inst),quizId,studentUid)).row;
      if(attempted&&attempted.cohortId===cohortId&&
        attempted.enrollmentRecordId===enrollment.enrollmentRecordId)
        verified.push({quizId,bestPercentage:attempted.bestPercentage});
    }
    const formative=G.mastery(skill,verified);
    // Official result exists ONLY after the dedicated exam approval workflow;
    // revalidate BOTH the exam attempt receipt and official approval receipt.
    const officialId=Official.officialId(examId,studentUid);
    const attemptSnap=await tx.get(root.collection('academy_exam_attempts').doc(officialId));
    let official=null;
    if(attemptSnap.exists){
      const attempt=attemptSnap.data();
      if(attempt.studentUid!==studentUid||attempt.examId!==examId||
        attempt.institutionId!==inst)throw Error('official_attempt_scope_mismatch');
      const audit=await tx.get(root.collection('academy_exam_attempt_audit')
        .doc(`${officialId}_r${attempt.revision}`));
      if(!audit.exists||audit.data()?.digest!==D.digestState(attempt))
        throw Error('official_attempt_receipt_failed');
      if(attempt.official){
        await Official.verifyPublishedGrade({tx,root,exam,attempt});
        official={status:'approved',examId,revision:attempt.official.revision,
          percent:attempt.official.percent,passed:attempt.official.passed,
          source:'academy_official_results_verified_approval'};
      }
    }
    return {studentUid,cohortId,competencyId:skillId,
      formative:{...formative,source:'verified_practice_quiz_attempts'},
      official:official||{status:'not_published',examId,percent:null},
      combinedScore:null,gradeBookWrite:false,
      notice:'official_grade_and_formative_evidence_are_independent_and_must_never_be_averaged'};
  });
}
module.exports={run};
