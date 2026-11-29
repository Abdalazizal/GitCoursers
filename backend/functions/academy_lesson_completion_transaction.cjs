
'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const {verifyLatestAudit}=require('./academy_program_admissions_transaction.cjs');
const {verifyCourseEnrollment}=require('./academy_internal_course_link.cjs');
const {assertPublishedParent}=require('./academy_workflow_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const {runCompletionReviewQueue}=require('./academy_completion_review_queue.cjs');
const {runCompletionCohortReport}=require('./academy_completion_cohort_report.cjs');
const Inbox=require('./academy_learning_inbox_logic.cjs');
const Batch=require('./academy_completion_batch_logic.cjs');
const UnitAccess=require('./academy_unit_availability_logic.cjs');
const UnitRate=require('./academy_unit_cohort_rate_logic.cjs');
function refs(root){return {
  lessons:root.collection('academy_lesson_completions'),
  lessonAudit:root.collection('academy_lesson_completion_audit'),
  courses:root.collection('academy_course_completions'),
  courseAudit:root.collection('academy_course_completion_audit')};}
function receipt(tx,audit,id,row,action,actor,stamp,root,recipientUid,day){
  tx.create(audit.doc(`${id}_r${row.revision}`),{
    recordId:id,revision:row.revision,digest:L.digest(row),
    action,actorUid:actor,at:stamp(),schemaVersion:1});
  Inbox.append(tx,root,row,action,recipientUid,actor,stamp,day);
}
async function record(tx,collection,audit,id,inst,kind){
  const snap=await tx.get(collection.doc(id));
  if(!snap.exists)return null;
  const row=H.checkRecord(snap.data(),id,inst,kind);
  const event=await tx.get(audit.doc(`${id}_r${row.revision}`));
  if(!event.exists||event.data().recordId!==id||
    event.data().revision!==row.revision||event.data().digest!==L.digest(row))
    throw new Error('completion_audit_integrity_failed');
  return row;
}
async function studentProof(tx,root,auth,anc,cohortId){
  L.member(auth,root.id,['student']);
  return (await T.learner(tx,{root},auth,anc,cohortId)).proof;
}
async function employeeProof(tx,root,auth,anc,cohortId,uid,action){
  const role=L.member(auth,root.id,['admin','teacher']);
  if(action==='verify'||(action==='viewLesson'&&role==='teacher')||
    (action==='viewCohort'&&role==='teacher')){
    if(role!=='teacher'||(action==='viewCohort'?anc.course.lastEditorUid:anc.lesson.lastEditorUid)!==auth.uid)
      throw new Error('permission_denied');
  }else if(role!=='admin')throw new Error('permission_denied');
  // Grant and registration are both validated by server-owned department records.
  // Teachers need an explicit department edit grant; administrators approve grant.
  const right=role==='teacher'?'edit':'approve';
  const proof=await verifyCourseEnrollment({tx,root,auth,
    institutionId:root.id,courseContext:{departmentId:anc.department.recordId,
      trackId:anc.track.recordId,cohortId},
    disciplineId:anc.discipline.recordId,studentUid:uid,right});
  const appRef=root.collection('academy_program_admissions').doc(anc.program.recordId);
  const application=await tx.get(appRef.collection('applications').doc(uid));
  const row=application.exists?application.data():null;
  if(!row||row.studentUid!==uid||row.status!=='admitted')
    throw new Error('program_admission_required');
  await verifyLatestAudit(tx,{root,catalog:root.collection('academy_catalog')
    .doc(anc.program.recordId),audits:appRef.collection('audit')},row);
  return proof;
}
function binding(id,courseId,lessonId,uid,cohortId,proof,row){
  if(!row)return;
  if(row.recordId!==id||row.studentUid!==uid||row.cohortId!==cohortId||
    row.courseId!==courseId||row.lessonId!==(lessonId||undefined)||
    row.enrollmentRecordId!==proof.enrollmentRecordId)
    throw new Error('completion_record_binding_failed');
}
async function lessonSet(tx,root,anc){
  const q=root.collection('academy_catalog').where('parentId','==',anc.course.recordId)
    .where('type','==','lesson').where('status','==','published')
    .orderBy('__name__').limit(H.MAX_PUBLISHED_LESSONS+1);
  const snaps=await tx.get(q);
  if(snaps.size>H.MAX_PUBLISHED_LESSONS)
    throw new Error('completion_lesson_count_requires_batching');
  const rows=[];
  for(const doc of snaps.docs){
    const row=doc.data();
    if(!row||row.recordId!==doc.id||row.type!=='lesson'||
      row.institutionId!==root.id||row.parentId!==anc.course.recordId||
      row.status!=='published'||!Number.isSafeInteger(row.revision)||row.revision<1||
      !(anc.course.outline||[]).some(u=>u.id===row.unitId))
      throw new Error('completion_lesson_integrity_failed');
    assertPublishedParent('lesson',anc.course,root.id,anc.course.recordId);
    rows.push(row);
  }
  if(!rows.length)throw new Error('completion_no_published_lessons');
  return rows;
}
async function evaluateCourse(tx,collections,root,anc,uid,cohortId,proof){
  const lessons=await lessonSet(tx,root,anc);
  const states=[];
  for(const lesson of lessons){
    const id=H.entryId('lesson',anc.course.recordId,lesson.recordId,
      cohortId,proof.enrollmentRecordId,uid);
    const row=await record(tx,collections.lessons,collections.lessonAudit,id,root.id,'lesson');
    binding(id,anc.course.recordId,lesson.recordId,uid,cohortId,proof,row);
    const valid=row?.status==='approved'&&row.lessonRevision===lesson.revision&&
      row.courseRevision===anc.course.revision;
    states.push({lessonId:lesson.recordId,title:lesson.title,
      status:valid?'approved':row?.status==='approved'?'stale':row?.status||'not_requested'});
  }
  return {lessons:states,restrictedUnits:lessons.filter(row=>
      !require('./academy_lesson_access_logic.cjs').isAvailable(row,anc.course)).length,
    allApproved:states.every(s=>s.status==='approved'),
    lessonCount:states.length,lessonSetDigest:H.lessonSetDigest(anc.course,lessons)};
}
async function runLearningCompletion({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>2500)throw new Error('invalid_completion_request');
  const inst=L.identifier(input.institutionId,L.INST);
  const action=input.action;
  if(action==='reviewQueue')return runCompletionReviewQueue({db,input,auth});
  if(action==='cohortReport')return runCompletionCohortReport({db,input,auth});
  if(['batchStatus','startCourseBatch','advanceCourseBatch','finishCourseBatch'].includes(action))
    return require('./academy_completion_batch_transaction.cjs').runCompletionBatch(
      {db,input,auth,serverTimestamp,now});
  if(!['lessonStatus','requestLesson','verifyLesson','approveLesson',
    'rejectLesson','revokeLesson','courseStatus','approveCourse','revokeCourse']
      .includes(action))throw new Error('invalid_completion_action');
  const uid=L.identifier(auth?.uid,L.UID);
  const role=L.member(auth,inst);
  const cohortId=L.identifier(input.cohortId);
  const courseAction=['courseStatus','approveCourse','revokeCourse'].includes(action);
  const courseId=L.identifier(input.courseId);
  const studentUid=role==='student'?uid:L.identifier(input.studentUid,L.UID);
  const root=db.collection('institutions').doc(inst),collections=refs(root);
  const day=H.stampDay(now);
  return db.runTransaction(async tx=>{
    const anc=courseAction?await C.courseAncestry(tx,root,inst,courseId):
      await T.ancestry(tx,root,inst,L.identifier(input.lessonId));
    if(anc.course.recordId!==courseId)throw new Error('completion_course_mismatch');
    const proof=role==='student'?await studentProof(tx,root,auth,anc,cohortId):
      await employeeProof(tx,root,auth,anc,cohortId,studentUid,
        action==='verifyLesson'?'verify':action==='lessonStatus'?'viewLesson':'approve');
    const id=H.entryId(courseAction?'course':'lesson',courseId,
      courseAction?null:anc.lesson.recordId,cohortId,proof.enrollmentRecordId,studentUid);
    const collection=courseAction?collections.courses:collections.lessons;
    const audit=courseAction?collections.courseAudit:collections.lessonAudit;
    const previous=await record(tx,collection,audit,id,inst,courseAction?'course':'lesson');
    const epochKey=H.entryId('course',courseId,null,cohortId,
      proof.enrollmentRecordId,studentUid);
    const studentEpoch=!courseAction&&action!=='lessonStatus'?
      await Batch.getEpoch(tx,root,courseId,epochKey):null;
    const rateEpochKey=!courseAction&&action!=='lessonStatus'?
      UnitRate.cohortEpochId(courseId,cohortId):null;
    const rateEpoch=rateEpochKey?await Batch.getEpoch(tx,root,courseId,rateEpochKey):null;
    function bump(){
      if(studentEpoch!==null)Batch.writeEpoch(tx,root,courseId,epochKey,studentEpoch);
      if(rateEpoch!==null)Batch.writeEpoch(tx,root,courseId,rateEpochKey,rateEpoch);
    }
    binding(id,courseId,courseAction?null:anc.lesson.recordId,studentUid,cohortId,proof,previous);
    if(action==='lessonStatus')return {record:H.publicRecord(previous),
      current:previous?.status==='approved'&&previous.lessonRevision===anc.lesson.revision&&
        previous.courseRevision===anc.course.revision?'approved':
        previous?.status==='approved'?'stale':previous?.status||'not_requested',
      scope:H.SCOPE};
    if(action==='courseStatus'){
      // Fast bounded probe routes large courses to the multi-transaction protocol.
      const query=root.collection('academy_catalog').where('parentId','==',courseId)
        .where('type','==','lesson').where('status','==','published')
        .orderBy('__name__').limit(H.MAX_PUBLISHED_LESSONS+1);
      const probe=await tx.get(query);
      if(probe.size>H.MAX_PUBLISHED_LESSONS){
        const epoch=await Batch.getEpoch(tx,root,courseId);
        const learnerEpoch=await Batch.getEpoch(tx,root,courseId,id);
        const valid=previous?.status==='approved'&&previous.batchVersion===1&&
          previous.courseRevision===anc.course.revision&&
          previous.catalogEpoch===epoch&&previous.studentEpoch===learnerEpoch;
        return {status:valid?'approved':previous?.status==='approved'?'stale':
          previous?.status||'not_requested',record:H.publicRecord(previous),
          allApproved:valid,lessonCount:valid?previous.lessonCount:null,
          lessons:[],largeCourse:true,scope:H.SCOPE};
      }
      const evalResult=await evaluateCourse(tx,collections,root,anc,studentUid,cohortId,proof);
      if(role==='student'&&evalResult.restrictedUnits>0){
        // Course completion is not disclosed through inaccessible lesson titles.
        return {status:'restricted_units',allApproved:false,lessons:[],
          restrictedUnits:evalResult.restrictedUnits,record:H.publicRecord(previous),scope:H.SCOPE};
      }
      const valid=previous?.status==='approved'&&evalResult.allApproved&&
        previous.courseRevision===anc.course.revision&&
        previous.lessonSetDigest===evalResult.lessonSetDigest;
      return {status:valid?'approved':previous?.status==='approved'?'stale':
        previous?.status||'not_requested',record:H.publicRecord(previous),
        ...evalResult,scope:H.SCOPE};
    }
    L.revision(input.expectedRevision,previous?.revision||0);
    if(action==='requestLesson'){
      if(role!=='student')throw new Error('permission_denied');
      const stale=previous?.status==='approved'&&
        (previous.lessonRevision!==anc.lesson.revision||
         previous.courseRevision!==anc.course.revision);
      if(previous&&!['rejected','revoked'].includes(previous.status)&&!stale)
        throw new Error('invalid_completion_transition');
      const next={recordId:id,kind:'lesson',institutionId:inst,
        courseId,lessonId:anc.lesson.recordId,studentUid,cohortId,
        enrollmentRecordId:proof.enrollmentRecordId,
        lessonRevision:anc.lesson.revision,courseRevision:anc.course.revision,
        status:'requested',revision:(previous?.revision||0)+1,
        requestedOn:day,studentNote:H.note(input.note??''),
        verifierUid:null,verifierNote:null,approverUid:null,reviewReason:null,completedOn:null};
      if(previous)tx.set(collection.doc(id),{...next,updatedAt:serverTimestamp()});
      else tx.create(collection.doc(id),{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
      receipt(tx,audit,id,next,action,uid,serverTimestamp,root,
        action==='requestLesson'?anc.lesson.lastEditorUid:studentUid,day);
      bump();
      return {record:H.publicRecord(next),scope:H.SCOPE};
    }
    if(courseAction){
      if(role!=='admin')throw new Error('permission_denied');
      if(action==='approveCourse'){
        const evaluation=await evaluateCourse(tx,collections,root,anc,studentUid,cohortId,proof);
        if(previous?.status==='approved'&&
          previous.courseRevision===anc.course.revision&&
          previous.lessonSetDigest===evaluation.lessonSetDigest&&
          evaluation.allApproved)throw new Error('invalid_completion_transition');
        if(!evaluation.allApproved)throw new Error('completion_lessons_not_approved');
        const next={recordId:id,kind:'course',institutionId:inst,
          courseId,studentUid,cohortId,enrollmentRecordId:proof.enrollmentRecordId,
          courseRevision:anc.course.revision,
          lessonSetDigest:evaluation.lessonSetDigest,lessonCount:evaluation.lessonCount,
          status:'approved',revision:(previous?.revision||0)+1,
          requestedOn:previous?.requestedOn||day,studentNote:'',
          verifierUid:null,verifierNote:null,approverUid:uid,reviewReason:'',completedOn:day};
        await require('./academy_prerequisite_evidence_epoch.cjs').bump(
          tx,root,cohortId,serverTimestamp);
      if(previous)tx.set(collection.doc(id),{...next,updatedAt:serverTimestamp()});
        else tx.create(collection.doc(id),{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
        receipt(tx,audit,id,next,action,uid,serverTimestamp,root,
        action==='requestLesson'?anc.lesson.lastEditorUid:studentUid,day);
        return {record:H.publicRecord(next),scope:H.SCOPE};
      }
      if(previous?.status!=='approved')throw new Error('invalid_completion_transition');
      const next={...previous,status:'revoked',revision:previous.revision+1,
        reviewReason:H.note(input.reason,true),completedOn:null,approverUid:uid};
      await require('./academy_prerequisite_evidence_epoch.cjs').bump(
          tx,root,cohortId,serverTimestamp);
      tx.set(collection.doc(id),{...next,updatedAt:serverTimestamp()});
      receipt(tx,audit,id,next,action,uid,serverTimestamp,root,
        action==='requestLesson'?anc.lesson.lastEditorUid:studentUid,day);
      return {record:H.publicRecord(next),scope:H.SCOPE};
    }
    if(!previous)throw new Error('completion_request_required');
    if(action!=='revokeLesson'&&
      (previous.lessonRevision!==anc.lesson.revision||
       previous.courseRevision!==anc.course.revision))
      throw new Error('completion_content_changed');
    if(action==='verifyLesson'){
      if(role!=='teacher'||previous.status!=='requested')
        throw new Error('invalid_completion_transition');
      const next={...previous,status:'verified',revision:previous.revision+1,
        verifierUid:uid,verifierNote:H.note(input.note,true)};
      tx.set(collection.doc(id),{...next,updatedAt:serverTimestamp()});
      receipt(tx,audit,id,next,action,uid,serverTimestamp,root,
        action==='requestLesson'?anc.lesson.lastEditorUid:studentUid,day);
      bump();
      return {record:H.publicRecord(next),scope:H.SCOPE};
    }
    if(role!=='admin')throw new Error('permission_denied');
    if(action==='approveLesson'){
      if(previous.status!=='verified'||!previous.verifierUid||
        previous.verifierUid===uid||previous.studentUid===uid)
        throw new Error('separation_of_duties');
      const next={...previous,status:'approved',revision:previous.revision+1,
        approverUid:uid,reviewReason:'',completedOn:day};
      await require('./academy_prerequisite_evidence_epoch.cjs').bump(
          tx,root,cohortId,serverTimestamp);
      tx.set(collection.doc(id),{...next,updatedAt:serverTimestamp()});
      receipt(tx,audit,id,next,action,uid,serverTimestamp,root,
        action==='requestLesson'?anc.lesson.lastEditorUid:studentUid,day);
      bump();
      return {record:H.publicRecord(next),scope:H.SCOPE};
    }
    if(action==='rejectLesson'&&['requested','verified'].includes(previous.status)){
      const next={...previous,status:'rejected',revision:previous.revision+1,
        approverUid:uid,reviewReason:H.note(input.reason,true),completedOn:null};
      tx.set(collection.doc(id),{...next,updatedAt:serverTimestamp()});
      receipt(tx,audit,id,next,action,uid,serverTimestamp,root,
        action==='requestLesson'?anc.lesson.lastEditorUid:studentUid,day);
      bump();
      return {record:H.publicRecord(next),scope:H.SCOPE};
    }
    if(action==='revokeLesson'&&previous.status==='approved'){
      const next={...previous,status:'revoked',revision:previous.revision+1,
        approverUid:uid,reviewReason:H.note(input.reason,true),completedOn:null};
      await require('./academy_prerequisite_evidence_epoch.cjs').bump(
          tx,root,cohortId,serverTimestamp);
      tx.set(collection.doc(id),{...next,updatedAt:serverTimestamp()});
      receipt(tx,audit,id,next,action,uid,serverTimestamp,root,
        action==='requestLesson'?anc.lesson.lastEditorUid:studentUid,day);
      bump();
      return {record:H.publicRecord(next),scope:H.SCOPE};
    }
    throw new Error('invalid_completion_transition');
  });
}
module.exports={runLearningCompletion,record,employeeProof,lessonSet,evaluateCourse};
