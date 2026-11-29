'use strict';
const R=require('./academy_competency_rubric_logic.cjs');
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Skill=require('./academy_competencies_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const Gate=require('./academy_lesson_access_logic.cjs');
const Evidence=require('./academy_competency_evidence_transaction.cjs');
const Prereq=require('./academy_unit_prerequisites.cjs');
const Dept=require('./academy_department_enterprise_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const CohortGaps=require('./academy_competency_cohort_gaps_transaction.cjs');
function note(value){
  if(typeof value!=='string'||value.trim().length<12||value.length>600||
     /[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(value))
    throw Error('invalid_rubric_feedback');
  return value.trim();
}
function collections(root){return {assessments:root.collection('academy_competency_rubric_assessments'),
  receipts:root.collection('academy_competency_rubric_audit'),
  competencies:root.collection('academy_competencies'),
  skillReceipts:root.collection('academy_competency_receipts')};}
async function skill(tx,c,id,inst,courseId){
  const s=await tx.get(c.competencies.doc(id));
  const r=G.expect(s.exists?s.data():null,id,inst,courseId);
  const receipt=await tx.get(c.skillReceipts.doc(`${id}_r${r.revision}`));
  if(!receipt.exists||receipt.data()?.digest!==G.digest(r))throw Error('competency_receipt_failed');
  if(r.status!=='published')throw Error('competency_not_published');
  return r;
}
async function assessment(tx,c,id,inst,courseId){
  const snap=await tx.get(c.assessments.doc(id));
  if(!snap.exists)return null;
  const row=R.expect(snap.data(),id,inst,courseId);
  const a=await tx.get(c.receipts.doc(`${id}_r${row.revision}`));
  if(!a.exists||a.data()?.assessmentId!==id||a.data()?.revision!==row.revision||
     a.data()?.digest!==R.digest(row))throw Error('rubric_assessment_receipt_failed');
  return row;
}
function write(tx,c,row,auth,action,stamp,isNew){
  const ref=c.assessments.doc(row.assessmentId);
  if(isNew)tx.create(ref,{...row,createdAt:stamp(),updatedAt:stamp()});
  else tx.set(ref,{...row,createdAt:row.createdAt??stamp(),updatedAt:stamp()});
  tx.create(c.receipts.doc(`${row.assessmentId}_r${row.revision}`),{
    assessmentId:row.assessmentId,revision:row.revision,digest:R.digest(row),
    actorUid:auth.uid,action,at:stamp()});
}
async function authorized(tx,root,anc,auth,right){
  if(auth.token.role==='student')return;
  if(auth.token.role==='teacher'){
    if(right==='approve'||anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
    return;
  }
  const snap=await tx.get(root.collection('academy_department_access')
    .doc(Dept.accessKey(anc.department.recordId,auth.uid)));
  D.assertAccess(auth,snap.exists?snap.data():null,anc.department.recordId,right);
}
/** Revalidate real enrollment, published quizzes, receipt-protected attempts,
 * lesson visibility, and each criterion's declared evidence. */
async function proof(tx,db,root,anc,auth,studentUid,cohortId,competency,criteria,now){
  const lessonRef=root.collection('academy_catalog').doc(competency.lessonIds[0]);
  const ls=await tx.get(lessonRef),first=ls.exists?ls.data():null;
  if(!first||first.status!=='published'||first.recordId!==competency.lessonIds[0]||
      first.parentId!==anc.course.recordId)throw Error('rubric_lesson_unavailable');
  for(const lessonId of competency.lessonIds){
    const ls=await tx.get(root.collection('academy_catalog').doc(lessonId));
    const lesson=ls.exists?ls.data():null;
    if(!lesson||lesson.recordId!==lessonId||lesson.parentId!==anc.course.recordId||
        lesson.status!=='published'||!Gate.isAvailable(lesson,anc.course,now()))
      throw Error('rubric_lesson_unavailable');
  }
  const enrol=auth.token.role==='student'
    ? (await T.learner(tx,T.context(db,root.id),auth,{...anc,lesson:first},cohortId)).proof
    : await Proof.employeeProof(tx,root,auth,{...anc,lesson:first},cohortId,studentUid,
      auth.token.role==='teacher'?'viewLesson':'approve');
  if(auth.token.role==='student'&&auth.uid!==studentUid)throw Error('permission_denied');
  for(const lessonId of competency.lessonIds){
    const lessonSnap=await tx.get(root.collection('academy_catalog').doc(lessonId));
    const lesson=lessonSnap.exists?lessonSnap.data():null;
    await Prereq.assertLessonUnlocked(tx,root,anc.course,lesson,studentUid,
      cohortId,enrol);
  }
  const evidence={};
  for(const quizId of new Set(criteria.map(s=>s.evidenceQuizId))){
    const quiz=await P.quizRow(tx,P.context(db,root.id),quizId);
    if(quiz.status!=='published'||!competency.quizIds.includes(quizId)||
      !competency.lessonIds.includes(quiz.lessonId))throw Error('rubric_evidence_quiz_invalid');
    const lessonSnap=await tx.get(root.collection('academy_catalog').doc(quiz.lessonId));
    const lesson=lessonSnap.exists?lessonSnap.data():null;
    if(!lesson||lesson.recordId!==quiz.lessonId||lesson.parentId!==anc.course.recordId||
       lesson.status!=='published'||!Gate.isAvailable(lesson,anc.course,now()))
      throw Error('rubric_lesson_unavailable');
    await Prereq.assertLessonUnlocked(tx,root,anc.course,lesson,studentUid,cohortId,enrol);
    const attempted=(await P.attemptRow(tx,P.context(db,root.id),quizId,studentUid)).row;
    if(!attempted||attempted.cohortId!==cohortId||
       attempted.enrollmentRecordId!==enrol.enrollmentRecordId)
      throw Error('rubric_verified_evidence_required');
    evidence[quizId]=attempted.revision;
  }
  const files={};
  for(const criterion of criteria){
    if(!criterion.evidenceId)continue;
    const evidenceRow=await Evidence.get(tx,root.collection('academy_competency_evidence').doc(criterion.evidenceId),
      root.collection('academy_competency_evidence_audit'),criterion.evidenceId,root.id,
      anc.course.recordId,competency.competencyId,cohortId);
    if(evidenceRow.studentUid!==studentUid||evidenceRow.criterionId!==criterion.criterionId||
       evidenceRow.status!=='approved'||evidenceRow.skillRevision!==competency.revision)
       throw Error('rubric_performance_evidence_unapproved');
    files[criterion.criterionId]={evidenceId:criterion.evidenceId,revision:evidenceRow.revision};
  }
  return {enrollmentRecordId:enrol.enrollmentRecordId,evidence,files};
}
async function run({db,input,auth,serverTimestamp,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>17000)
    throw Error('invalid_rubric_request');
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId),
    competenceId=G.id(input.competencyId),cohortId=G.id(input.cohortId),
    action=input.action,role=L.member(auth,inst);
  if(!['rubricSave','rubricSubmit','rubricApprove','rubricReject','rubricDetail','rubricList'].includes(action))
    throw Error('invalid_rubric_action');
  const studentUid=action==='rubricList'?null:G.id(input.studentUid||auth.uid);
  if(role==='student'&&action!=='rubricList'&&studentUid!==auth.uid)
    throw Error('permission_denied');
  const root=db.collection('institutions').doc(inst),c=collections(root);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    if(action==='rubricList'){
      if(input.format!==undefined&&input.format!=='csv')throw Error('invalid_rubric_export_format');
      if(role==='student')throw Error('permission_denied');
      await authorized(tx,root,anc,auth,'view');
      let q=c.assessments.where('courseId','==',courseId).where('cohortId','==',cohortId)
        .where('competencyId','==',competenceId).orderBy('__name__');
      if(input.cursor)q=q.startAfter(G.id(input.cursor));
      const page=await tx.get(q.limit(11));
      const items=[],selected=[];
      for(const doc of page.docs.slice(0,10)){
        const row=await assessment(tx,c,doc.id,inst,courseId);
        if(role==='teacher'&&row.teacherUid!==auth.uid)continue;
        selected.push(row);items.push(R.publicRow(row,true));
      }
      return {items,nextCursor:page.size>10?page.docs[9].id:null,hasMore:page.size>10,
        metrics:R.pageSummary(selected),
        ...(input.format==='csv'?{csv:R.csvPage(selected)}:{}),
        scope:'approved_or_pending_rubric_assessments_page_not_cohort_mastery_rate'};
    }
    const s=await skill(tx,c,competenceId,inst,courseId);
    if(role==='student'&&action!=='rubricDetail')throw Error('permission_denied');
    await authorized(tx,root,anc,auth,
      ['rubricApprove','rubricReject'].includes(action)?'approve':
      action==='rubricDetail'?'view':'edit');
    const cycle=input.cycle??1,id=R.key(competenceId,cohortId,studentUid,cycle);
    const prior=await assessment(tx,c,id,inst,courseId);
    if(action==='rubricDetail'){
      let liveEnrollment=null;
      if(role==='student'){
        for(const lessonId of s.lessonIds){
          const lessonSnap=await tx.get(root.collection('academy_catalog').doc(lessonId));
          const lesson=lessonSnap.exists?lessonSnap.data():null;
          if(!lesson||lesson.status!=='published'||lesson.recordId!==lessonId||
              lesson.parentId!==courseId||!Gate.isAvailable(lesson,anc.course,now()))
            throw Error('rubric_lesson_unavailable');
          liveEnrollment=(await T.learner(tx,T.context(db,inst),auth,{...anc,lesson},cohortId)).proof;
        }
      }
      if(!prior||role==='student'&&prior.status!=='approved'||
         role==='student'&&prior.enrollmentRecordId!==liveEnrollment?.enrollmentRecordId||
         role==='teacher'&&prior.teacherUid!==auth.uid)
        throw Error('rubric_assessment_not_found');
      return {item:R.publicRow(prior,role!=='student')};
    }
    if(action==='rubricSave'){
      if(role!=='teacher')throw Error('permission_denied');
      if(prior&&(!['draft','rejected'].includes(prior.status)||prior.teacherUid!==auth.uid))
        throw Error('rubric_assessment_locked');
      L.revision(input.expectedRevision,prior?.revision||0);
      const criteria=R.scores(s,input.criteria);
      const validated=await proof(tx,db,root,anc,auth,studentUid,cohortId,s,criteria,now);
      const next={assessmentId:id,institutionId:inst,courseId,cohortId,
        competencyId:competenceId,competencyRevision:s.revision,cycle,
        studentUid,teacherUid:auth.uid,reviewerUid:null,status:'draft',
        criteria,score:R.weighted(criteria),
        feedback:note(input.feedback),
        enrollmentRecordId:validated.enrollmentRecordId,
        evidenceRevisions:validated.evidence,performanceEvidence:validated.files,revision:(prior?.revision||0)+1};
      write(tx,c,next,auth,'save',serverTimestamp,!prior);
      return {assessmentId:id,status:'draft',revision:next.revision,score:null};
    }
    if(!prior)throw Error('rubric_assessment_not_found');
    L.revision(input.expectedRevision,prior.revision);
    if(s.revision!==prior.competencyRevision)throw Error('rubric_competency_changed');
    const validated=await proof(tx,db,root,anc,auth,studentUid,cohortId,s,prior.criteria,now);
    if(validated.enrollmentRecordId!==prior.enrollmentRecordId||
       JSON.stringify(validated.evidence)!==JSON.stringify(prior.evidenceRevisions)||
       JSON.stringify(validated.files)!==JSON.stringify(prior.performanceEvidence||{}))
      throw Error('rubric_evidence_changed');
    let status;
    if(action==='rubricSubmit'){
      if(role!=='teacher'||prior.teacherUid!==auth.uid||
         !['draft','rejected'].includes(prior.status))throw Error('rubric_transition_invalid');
      status='submitted';
    }else{
      if(role!=='admin'||prior.status!=='submitted'||prior.teacherUid===auth.uid)
        throw Error('separation_of_duties');
      if(action==='rubricReject'&&(!input.reason||String(input.reason).trim().length<12||
         String(input.reason).length>400))throw Error('rubric_rejection_reason_required');
      status=action==='rubricApprove'?'approved':'rejected';
    }
    const next={...prior,status,revision:prior.revision+1,
      reviewerUid:role==='admin'?auth.uid:prior.reviewerUid,
      decisionReason:status==='rejected'?String(input.reason).trim():''};
    if(status==='approved')await CohortGaps.bumpRubricEpoch(tx,root,courseId,
      competenceId,cohortId,serverTimestamp);
    write(tx,c,next,auth,action,serverTimestamp,false);
    return {assessmentId:id,status,revision:next.revision,
      score:status==='approved'?next.score:null};
  });
}
module.exports={run,collections,assessment,skill,proof};
