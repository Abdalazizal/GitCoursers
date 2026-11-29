'use strict';
const {createHash}=require('node:crypto');
const {isDeepStrictEqual}=require('node:util');
const {planDraft,planDecision,assertStudent,assertOfficialActor,makeAudit,
  assertApprovedProvenance,EXAM_ID_PREFIX,EXAM_SOURCE_PREFIX}=require('./academy_internal_results_logic.cjs');
const {publishedParent}=require('./academy_internal_results_transaction.cjs');
const {verifyCourseEnrollment,assertCourseGrant}=require('./academy_internal_course_link.cjs');
const {assertId,assertUid,digestState}=require('./academy_department_enterprise_logic.cjs');

function officialId(examId,studentUid) {
  assertId(examId);assertUid(studentUid);
  const digest=createHash('sha256').update(JSON.stringify([examId,studentUid])).digest('hex');
  return EXAM_ID_PREFIX+digest;
}

async function load({tx,root,exam,studentUid,expectedOfficialRevision}) {
  if(exam.status!=='approved')throw new Error('exam_not_approved');
  const recordId=officialId(exam.examId,studentUid);
  const ref=root.collection('academy_official_results').doc(recordId);
  const audits=root.collection('academy_official_audit');
  const snap=await tx.get(ref);
  const before=snap.exists?snap.data():null;
  if(!Number.isSafeInteger(expectedOfficialRevision) || expectedOfficialRevision!==(before?.revision||0))
    throw new Error('revision_conflict');
  const courseContext={departmentId:exam.departmentId,cohortId:exam.cohortId,trackId:exam.courseId};
  const sourceReference=EXAM_SOURCE_PREFIX+exam.examId;
  if(before && (before.examId!==exam.examId || before.recordId!==recordId ||
      before.studentUid!==studentUid || before.institutionId!==exam.institutionId ||
      before.sourceReference!==sourceReference || before.kind!=='assessment' ||
      !isDeepStrictEqual(before.courseContext,courseContext)))throw new Error('exam_result_scope_mismatch');
  if(before?.current){
    const audit=await tx.get(audits.doc(recordId+'_r'+before.current.approvalRevision));
    assertApprovedProvenance({institutionId:exam.institutionId,recordId,row:before,
      audit:audit.exists?audit.data():null});
  }
  return {before,courseContext,sourceReference,recordId,ref,audits};
}

async function verifyPublishedGrade({tx,root,exam,attempt}) {
  const {before,recordId}=await load({tx,root,exam,studentUid:attempt.studentUid,
    expectedOfficialRevision:attempt.officialRevision});
  const published=before?.current;
  const summary=attempt.official;
  if(!published?.active || recordId!==summary.recordId ||
      published.approvalRevision!==summary.revision || published.percent!==summary.percent ||
      published.result!==(summary.passed?'passed':'failed') ||
      published.approvedAt!==summary.approvedAt || published.approvedBy!==summary.reviewerUid)
    throw new Error('exam_published_result_mismatch');
}

function submittedDigest(row) {
  return digestState({pending:row.pending,recordId:row.recordId,examId:row.examId,
    studentUid:row.studentUid,lastEditorUid:row.lastEditorUid,revision:row.revision});
}

// Defer all writes until every student in the enclosing Firestore transaction
// has passed eligibility and revision checks. Each event remains append-only.
function mutation(tx,refs,next,events,at) {
  const time=new Date(at);
  if(!Number.isFinite(time.getTime()))throw new Error('server_time_required');
  return {recordId:next.recordId,revision:next.revision,write(){
    tx.set(refs.ref,{...next,updatedAt:time});
    for(const event of events)tx.create(refs.audits.doc(event.auditId),{...event,loggedAt:time});
  }};
}

async function prepareOfficial({tx,root,auth,exam,studentUid,disciplineId,grade,
  expectedOfficialRevision,reason,at,student}) {
  const institutionId=exam.institutionId;
  assertOfficialActor(auth,institutionId,'edit');
  assertStudent(student,studentUid,institutionId);
  if(auth.uid===studentUid)throw new Error('separation_of_duties');
  if(typeof grade?.passed!=='boolean')throw new Error('invalid_marks');
  const refs=await load({tx,root,exam,studentUid,expectedOfficialRevision});
  const {before,courseContext,recordId,sourceReference}=refs;
  const fieldId=await publishedParent(tx,root,institutionId,disciplineId);
  await verifyCourseEnrollment({tx,root,auth,institutionId,courseContext,studentUid,disciplineId,right:'edit'});
  const fields={institutionId,recordId,studentUid,disciplineId,courseContext,sourceReference,
    kind:'assessment',result:grade.passed?'passed':'failed',percent:grade.percent,
    expectedRevision:expectedOfficialRevision,
    ...(before?.current?{mode:'correction',reason}:{mode:'initial'})};
  const draft={...planDraft(auth,fields,before,fieldId),examId:exam.examId};
  const submitted=planDecision(auth,{action:'submit',expectedRevision:draft.revision},draft,at);
  return mutation(tx,refs,submitted,[
    makeAudit({action:'save',actorUid:auth.uid,before,after:draft,at}),
    {...makeAudit({action:'submit',actorUid:auth.uid,before:draft,after:submitted,at}),
      submittedDigest:submittedDigest(submitted)},
  ],at);
}

async function reviewOfficial({tx,root,auth,exam,studentUid,expectedOfficialRevision,action,at,
  student,courseVerification,marked}) {
  const institutionId=exam.institutionId;
  assertOfficialActor(auth,institutionId,'review');
  if(!['approve','reject'].includes(action))throw new Error('invalid_decision');
  const refs=await load({tx,root,exam,studentUid,expectedOfficialRevision});
  const {before,courseContext}=refs;
  if(!before)throw new Error('not_found');
  if(auth.uid===before.lastEditorUid || auth.uid===studentUid)throw new Error('separation_of_duties');
  let verification=null;
  if(action==='approve'){
    assertStudent(student,studentUid,institutionId);
    const mode=before.current?'correction':'initial';
    if(!marked || typeof marked.passed!=='boolean' || marked.markerUid!==before.lastEditorUid ||
        marked.disciplineId!==before.disciplineId || marked.mode!==mode ||
        before.pending?.mode!==mode || !isDeepStrictEqual(before.pending?.record,{
          kind:'assessment',disciplineId:marked.disciplineId,sourceSystem:'academy_internal',
          sourceRecordId:refs.recordId,percent:marked.percent,result:marked.passed?'passed':'failed',
        }))throw new Error('exam_mark_evidence_mismatch');
    const receipt=await tx.get(refs.audits.doc(refs.recordId+'_r'+before.revision));
    const event=receipt.exists?receipt.data():null;
    if(!event || event.action!=='submit' || event.revision!==before.revision ||
        event.actorUid!==marked.markerUid || event.recordId!==refs.recordId ||
        event.institutionId!==institutionId || event.submittedDigest!==submittedDigest(before))
      throw new Error('exam_mark_evidence_mismatch');
    const fieldId=await publishedParent(tx,root,institutionId,before.disciplineId);
    if(fieldId!==before.fieldId)throw new Error('catalog_parent_changed');
    verification=await verifyCourseEnrollment({tx,root,auth,institutionId,courseContext,
      studentUid,disciplineId:before.disciplineId,right:'approve'});
    if(courseVerification && !isDeepStrictEqual(courseVerification,verification))
      throw new Error('course_enrollment_changed');
  }else{
    await assertCourseGrant({tx,root,auth,institutionId,courseContext,right:'approve'});
  }
  const next=planDecision(auth,{action,expectedRevision:expectedOfficialRevision},before,at,verification);
  if(action==='approve'){
    // The same Firestore transaction publishes the approved result and epoch.
    await require('./academy_prerequisite_evidence_epoch.cjs').bump(
      tx,root,exam.cohortId,()=>new Date(at));
  }
  return mutation(tx,refs,next,[makeAudit({action,actorUid:auth.uid,before,after:next,at})],at);
}

module.exports={officialId,prepareOfficial,reviewOfficial,verifyPublishedGrade};
