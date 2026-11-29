'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const Availability=require('./academy_unit_availability_logic.cjs');
const Inbox=require('./academy_learning_inbox_logic.cjs');
const Wallet=require('./academy_participation_wallet.cjs');
const {assertPublishedParent}=require('./academy_workflow_logic.cjs');
const {verifyCourseEnrollment}=require('./academy_internal_course_link.cjs');
const {verifyLatestAudit}=require('./academy_program_admissions_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');

function context(db,institutionId){
  L.identifier(institutionId,L.INST);
  const root=db.collection('institutions').doc(institutionId);
  return {root,assignments:root.collection('academy_training_assignments'),
    submissions:root.collection('academy_training_submissions'),
    audit:root.collection('academy_training_assignment_audit'),
    submissionAudit:root.collection('academy_training_submission_audit')};
}
function today(now){
  const value=now();if(!(value instanceof Date)||!Number.isFinite(value.getTime()))
    throw new Error('invalid_server_clock');
  return value.toISOString().slice(0,10);
}
function event(tx,collection,id,row,action,uid,stamp){
  tx.create(collection.doc(`${id}_r${row.revision}`),{
    recordId:id,revision:row.revision,action,actorUid:uid,
    digest:L.digest(row),at:stamp(),schemaVersion:1});
}
async function verifyEvent(tx,collection,id,row){
  const snap=await tx.get(collection.doc(`${id}_r${row.revision}`));
  if(!snap.exists||snap.data().digest!==L.digest(row)||
    snap.data().revision!==row.revision||snap.data().recordId!==id)
    throw new Error('training_audit_integrity_failed');
}
async function ancestry(tx,root,inst,lessonId){
  const catalog=root.collection('academy_catalog');
  let expectedId=L.identifier(lessonId),previous=null;
  const rows=[];
  for(const type of ['lesson','course','program','track','discipline','field']){
    const snap=await tx.get(catalog.doc(expectedId));
    const row=snap.exists?snap.data():null;
    if(!row||row.recordId!==expectedId||row.type!==type||
      row.institutionId!==inst||row.status!=='published')
      throw new Error('training_ancestor_not_published');
    if(previous)assertPublishedParent(previous.type,row,inst,expectedId);
    rows.push(row);previous=row;
    if(type!=='field')expectedId=L.identifier(row.parentId);
  }
  const [lesson,course,program,track,discipline,field]=rows;
  if(!discipline.departmentId)throw new Error('training_department_required');
  const ds=await tx.get(catalog.doc(L.identifier(discipline.departmentId)));
  const department=ds.exists?ds.data():null;
  if(!department||department.recordId!==discipline.departmentId||
    department.type!=='department'||department.status!=='published'||
    department.parentId!==field.recordId||department.institutionId!==inst)
    throw new Error('training_department_required');
  const unitIds=new Set((course.outline||[]).map(unit=>unit.id));
  if(!unitIds.has(lesson.unitId))throw new Error('training_lesson_unit_invalid');
  return {lesson,course,program,track,discipline,department};
}
async function manager(tx,ctx,auth,anc,ownerOnly=false,ownerUid){
  const role=L.member(auth,ctx.root.id,['teacher','admin']);
  if(role==='teacher'){
    if(ownerOnly?ownerUid!==auth.uid:anc.lesson.lastEditorUid!==auth.uid)
      throw new Error('permission_denied');
  }else{
    const ref=ctx.root.collection('academy_department_access').doc(
      T.accessKey(anc.department.recordId,auth.uid));
    const snap=await tx.get(ref);
    D.assertAccess(auth,snap.exists?snap.data():null,
      anc.department.recordId,'approve');
  }
}
async function learner(tx,ctx,auth,anc,cohortId,options={}){
  L.member(auth,ctx.root.id,['student']);
  if(anc.lesson)require('./academy_lesson_access_logic.cjs')
    .assertAvailable(anc.lesson,anc.course,new Date());
  L.identifier(cohortId);
  // Use the same paths as admission callables, no client-written assertions.
  const admissionRef=ctx.root.collection('academy_program_admissions')
    .doc(anc.program.recordId);
  const appRef=admissionRef.collection('applications').doc(auth.uid);
  const snap=await tx.get(appRef),row=snap.exists?snap.data():null;
  if(!row||row.status!=='admitted'||row.studentUid!==auth.uid)
    throw new Error('program_admission_required');
  await verifyLatestAudit(tx,{root:ctx.root,catalog:ctx.root.collection('academy_catalog').doc(
    anc.program.recordId),audits:admissionRef.collection('audit')},row);
  const proof=await verifyCourseEnrollment({tx,root:ctx.root,auth,
    institutionId:ctx.root.id,courseContext:{departmentId:anc.department.recordId,
      trackId:anc.track.recordId,cohortId},
    disciplineId:anc.discipline.recordId,studentUid:auth.uid,right:'self'});
  // The course-level institutional prerequisite applies to all course content.
  // It must use the same verified enrollment and trusted official score path.
  // A verified read-only eligibility preview may bypass enforcement to explain
  // a LOCKED resource; only trusted server code supplies this option.
  if(options.readOnlyEligibilityPreview!==true){
    const courseGate=await require('./academy_prerequisite_access.cjs').evaluateTarget(
      tx,ctx.root,anc.course,'course',anc.course.recordId,auth.uid,cohortId,proof);
    if(!courseGate.allowed)throw new Error('institutional_course_prerequisite_not_completed');
    if(anc.lesson)await require('./academy_unit_prerequisites.cjs')
      .assertLessonUnlocked(tx,ctx.root,anc.course,anc.lesson,auth.uid,cohortId,proof);
  }
  return {cohortId,proof};
}
function assignmentRef(ctx,id){return ctx.assignments.doc(L.identifier(id,L.HW));}
async function assignmentRow(tx,ctx,id){
  const snap=await tx.get(assignmentRef(ctx,id));
  const row=L.expectAssignment(snap.exists?snap.data():null,id,ctx.root.id);
  await verifyEvent(tx,ctx.audit,id,row);
  return row;
}
async function submissionRow(tx,ctx,id,uid){
  const sid=L.submissionId(id,uid),snap=await tx.get(ctx.submissions.doc(sid));
  if(!snap.exists)return {id:sid,row:null};
  const row=snap.data();
  if(row.submissionId!==sid||row.assignmentId!==id||row.studentUid!==uid||
    row.institutionId!==ctx.root.id||!Number.isSafeInteger(row.revision)||
    row.revision<1||!Number.isSafeInteger(row.attempts)||row.attempts<1)
    throw new Error('training_submission_integrity_failed');
  await verifyEvent(tx,ctx.submissionAudit,sid,row);
  return {id:sid,row};
}
function submissionPublic(row){
  if(!row)return null;
  return {submissionId:row.submissionId,assignmentId:row.assignmentId,
    status:row.status,revision:row.revision,attempts:row.attempts,
    answerText:row.answerText,evidenceUrl:row.evidenceUrl,
    feedback:row.feedback??null,submittedOn:row.submittedOn,studentUid:row.studentUid};
}
async function runTraining({db,input,auth,serverTimestamp,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>8500)throw new Error('invalid_training_request');
  const inst=L.identifier(input.institutionId,L.INST),action=input.action;
  if(!['save','submit','approve','reject','revoke','directory',
    'answer','roster','feedback'].includes(action))throw new Error('invalid_training_action');
  const role=L.member(auth,inst);
  const ctx=context(db,inst);
  const stamp=()=>serverTimestamp();
  const day=today(now);
  return db.runTransaction(async tx=>{
    if(action==='directory'){
      const lessonId=L.identifier(input.lessonId);
      const anc=await ancestry(tx,ctx.root,inst,lessonId);
      let enrollment=null;
      if(role==='student')enrollment=await learner(tx,ctx,auth,anc,input.cohortId);
      else await manager(tx,ctx,auth,anc);
      const snap=await tx.get(ctx.assignments.where('lessonId','==',lessonId).limit(41));
      if(snap.size>40)throw new Error('training_lesson_limit');
      const items=[];
      for(const doc of snap.docs){
        const row=L.expectAssignment(doc.data(),doc.id,inst);
        await verifyEvent(tx,ctx.audit,doc.id,row);
        if(row.lessonId!==lessonId)throw new Error('training_assignment_integrity_failed');
        if(role==='student'&&row.status!=='published')continue;
        if(role==='teacher'&&row.ownerUid!==auth.uid)continue;
        const submission=role==='student'?(await submissionRow(tx,ctx,doc.id,auth.uid)).row:null;
        items.push({...L.summary(row),submission:submissionPublic(submission)});
      }
      return {items,readOnly:role==='student',scope:'training_only_not_official',
        enrollmentRecordId:enrollment?.proof.enrollmentRecordId??null};
    }
    const assignmentId=L.identifier(input.assignmentId,L.HW);
    if(action==='save'){
      const lessonId=L.identifier(input.lessonId);
      const anc=await ancestry(tx,ctx.root,inst,lessonId);
      await manager(tx,ctx,auth,anc);
      const ref=assignmentRef(ctx,assignmentId),snap=await tx.get(ref);
      const previous=snap.exists?L.expectAssignment(snap.data(),assignmentId,inst):null;
      if(previous){
        await verifyEvent(tx,ctx.audit,assignmentId,previous);
        if(previous.ownerUid!==auth.uid||previous.lessonId!==lessonId||
          !['draft','rejected'].includes(previous.status))throw new Error('training_edit_locked');
      }
      L.revision(input.expectedRevision,previous?.revision||0);
      const profile=L.assignmentProfile(input);
      const count=await tx.get(ctx.assignments.where('lessonId','==',lessonId).limit(41));
      if(count.size>=40&&!previous)throw new Error('training_lesson_limit');
      const next={institutionId:inst,assignmentId,lessonId,...profile,
        status:'draft',revision:(previous?.revision||0)+1,
        ownerUid:auth.uid,reviewerUid:null};
      if(previous)tx.set(ref,{...next,updatedAt:stamp()});
      else tx.create(ref,{...next,createdAt:stamp(),updatedAt:stamp()});
      event(tx,ctx.audit,assignmentId,next,'save',auth.uid,stamp);
      return {status:next.status,revision:next.revision};
    }
    const previous=await assignmentRow(tx,ctx,assignmentId);
    const anc=await ancestry(tx,ctx.root,inst,previous.lessonId);
    if(action==='submit'||action==='approve'||action==='reject'||action==='revoke'){
      if(action==='submit'){
        await manager(tx,ctx,auth,anc,true,previous.ownerUid);
        if(previous.status!=='draft')throw new Error('invalid_training_transition');
      }else{
        if(role!=='admin')throw new Error('permission_denied');
        await manager(tx,ctx,auth,anc);
        if(previous.ownerUid===auth.uid&&action==='approve')throw new Error('separation_of_duties');
        if(action==='revoke' ? previous.status!=='published':previous.status!=='submitted')
          throw new Error('invalid_training_transition');
      }
      L.revision(input.expectedRevision,previous.revision);
      const reason=input.reason??'';
      if(typeof reason!=='string'||reason.length>400||
        (['reject','revoke'].includes(action)&&reason.trim().length<10))
        throw new Error('training_reason_required');
      const next={...previous,revision:previous.revision+1,
        status:action==='submit'?'submitted':action==='approve'?'published':
          action==='reject'?'rejected':'revoked',
        reviewerUid:action==='submit'?previous.reviewerUid:auth.uid,
        reviewReason:reason.trim()};
      if(action==='approve'||action==='revoke')
        await require('./academy_prerequisite_evidence_epoch.cjs').bump(
          tx,ctx.root,'',stamp);
      tx.set(assignmentRef(ctx,assignmentId),{...next,updatedAt:stamp()});
      event(tx,ctx.audit,assignmentId,next,action,auth.uid,stamp);
      return {status:next.status,revision:next.revision};
    }
    if(action==='answer'){
      if(previous.status!=='published')throw new Error('training_not_published');
      const enrollment=await learner(tx,ctx,auth,anc,input.cohortId);
      if(previous.dueOn&&day>previous.dueOn)throw new Error('training_deadline_passed');
      L.revision(input.expectedAssignmentRevision,previous.revision);
      const {id,row}=await submissionRow(tx,ctx,assignmentId,auth.uid);
      L.revision(input.expectedRevision,row?.revision||0);
      if(row && row.status!=='returned')throw new Error('training_answer_locked');
      if((row?.attempts||0)>=previous.maxAttempts)throw new Error('training_attempt_limit');
      const profile=L.answerProfile(input);
      const next={institutionId:inst,submissionId:id,assignmentId,
        studentUid:auth.uid,cohortId:input.cohortId,lessonId:previous.lessonId,
        ...profile,status:'submitted',revision:(row?.revision||0)+1,
        attempts:(row?.attempts||0)+1,submittedOn:day,feedback:null,
        enrollmentRecordId:enrollment.proof.enrollmentRecordId};
      const award=!row?await Wallet.prepareAward({tx,db,root:ctx.root,auth,kind:'assignment',activityId:assignmentId,courseId:anc.course.recordId,lessonId:previous.lessonId,evidenceId:id,evidenceRevision:next.revision,now:now().getTime()}):null;
      Wallet.commitAward(tx,award,stamp);
      const ref=ctx.submissions.doc(id);
      if(row)tx.set(ref,{...next,updatedAt:stamp()});
      else tx.create(ref,{...next,createdAt:stamp(),updatedAt:stamp()});
      event(tx,ctx.submissionAudit,id,next,'answer',auth.uid,stamp);
      return {submission:submissionPublic(next),scope:'training_only_not_official'};
    }
    if(action==='roster'){
      await manager(tx,ctx,auth,anc,true,previous.ownerUid);
      const snap=await tx.get(ctx.submissions.where('assignmentId','==',assignmentId).limit(101));
      if(snap.size>100)throw new Error('training_submission_page_limit');
      const items=[];
      for(const doc of snap.docs){
        const row=doc.data();
        if(doc.id!==L.submissionId(assignmentId,row.studentUid)||
          row.assignmentId!==assignmentId||row.institutionId!==inst)
          throw new Error('training_submission_integrity_failed');
        await verifyEvent(tx,ctx.submissionAudit,doc.id,row);
        items.push(submissionPublic(row));
      }
      return {items,scope:'training_only_not_official'};
    }
    if(action==='feedback'){
      await manager(tx,ctx,auth,anc,true,previous.ownerUid);
      const studentUid=L.identifier(input.studentUid,L.UID);
      const {id,row}=await submissionRow(tx,ctx,assignmentId,studentUid);
      if(!row||row.status!=='submitted')throw new Error('training_feedback_not_submitted');
      L.revision(input.expectedRevision,row.revision);
      const {decision,feedback}=L.feedbackProfile(input);
      if(decision==='return'&&row.attempts>=previous.maxAttempts)
        throw new Error('training_attempt_limit');
      const next={...row,status:decision==='return'?'returned':'reviewed',
        revision:row.revision+1,feedback,reviewerUid:auth.uid};
      await require('./academy_prerequisite_evidence_epoch.cjs').bump(
        tx,ctx.root,row.cohortId,stamp);
      tx.set(ctx.submissions.doc(id),{...next,updatedAt:stamp()});
      event(tx,ctx.submissionAudit,id,next,decision,auth.uid,stamp);
      Inbox.append(tx,ctx.root,{recordId:id,revision:next.revision,
        courseId:anc.course.recordId,lessonId:anc.lesson.recordId,
        cohortId:row.cohortId},
        decision==='return'?'trainingFeedbackReturned':'trainingFeedbackReviewed',
        studentUid,auth.uid,stamp,day);
      return {submission:submissionPublic(next),scope:'training_only_not_official'};
    }
    throw new Error('invalid_training_action');
  });
}
module.exports={runTraining,ancestry,learner,manager,context,verifyEvent,submissionRow,assignmentRow};
