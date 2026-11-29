'use strict';
/** Server-origin academic results. A mobile quiz completion is NEVER evidence.
 * Teacher submission + independent institution administrator approval are
 * required. Corrections and revocations preserve the former approved fact
 * until a new decision is committed with an append-only audit event. */
const {createHash}=require('node:crypto');
const {isDeepStrictEqual}=require('node:util');
const {digestState}=require('./academy_department_enterprise_logic.cjs');
const {recordOfEvidence}=require('./academy_verified_evidence.cjs');
const {parseCourseContext}=require('./academy_internal_course_link.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const INSTITUTION=/^[A-Za-z0-9_-]{3,80}$/;
const ALLOWED={
  initial:new Set(['institutionId','recordId','studentUid','disciplineId','kind',
    'percent','result','status','completedAt','sourceReference','courseContext','expectedRevision','mode']),
  correction:new Set(['institutionId','recordId','studentUid','disciplineId','kind',
    'percent','result','status','completedAt','sourceReference','courseContext','expectedRevision','mode','reason']),
  revoke:new Set(['institutionId','recordId','studentUid','disciplineId','kind',
    'courseContext','expectedRevision','mode','reason']),
};
function digestMatches(event,value) {
  if(event.digestVersion===2)return event.digest===digestState({current:value});
  if(event.digestVersion!==undefined)return false;
  // V6.09 hashed the writer's JSON order before Firestore sorted the map.
  const matches=candidate=>event.digest===createHash('sha256')
    .update(JSON.stringify(candidate)).digest('hex');
  if(matches(value))return true;
  if(!value || typeof value!=='object')return false;
  const ordered=(map,keys)=>Object.fromEntries([...new Set([...keys,...Object.keys(map)])]
    .filter(k=>Object.hasOwn(map,k)).map(k=>[k,map[k]]));
  const payloadKeys=['kind','disciplineId','sourceSystem','sourceRecordId','percent','result',
    'status','completedAt'];
  const approvalKeys=['studentUid','institutionId','fieldId','sourceReference','mode','active',
    'courseContext','courseVerification','approvalRevision','approvalAuditId','approvedBy','approvedAt'];
  const legacy={...value};
  if(value.courseVerification)legacy.courseVerification=ordered(value.courseVerification,
    ['enrollmentRecordId','enrollmentRevision','cohortRevision']);
  // The pending record and course context could already have made a round trip.
  // Preserve all fields when reconstructing either ordering, including unknown fields.
  const contexts=value.courseContext
    ?[value.courseContext,parseCourseContext(value.courseContext)]:[null];
  for(const ctx of contexts){
    if(ctx)legacy.courseContext=ctx;
    for(const keys of [payloadKeys,[...payloadKeys].sort()]){
      if(matches(ordered(legacy,[...keys,...approvalKeys])))return true;
    }
  }
  return false;
}
const EXAM_ID_PREFIX='shca_exam_result_';
const EXAM_SOURCE_PREFIX='academy-exam:';
function assertManualRoute(input) {
  if(input?.examId || String(input?.recordId||'').startsWith(EXAM_ID_PREFIX) ||
      String(input?.sourceReference||'').trim().startsWith(EXAM_SOURCE_PREFIX))
    throw new Error('exam_workflow_required');
}
function assertOfficialActor(auth,institutionId,operation) {
  if (!INSTITUTION.test(institutionId || '') || !UID.test(auth?.uid||'') ||
      auth.token?.email_verified !== true || auth.token?.institutionId!==institutionId) {
    throw new Error('unauthenticated_or_wrong_institution');
  }
  if (!((operation==='edit' && ['teacher','admin'].includes(auth.token.role)) ||
        (operation==='review' && auth.token.role==='admin'))) throw new Error('permission_denied');
  return auth.uid;
}
function assertStudent(user,studentUid,institutionId) {
  if (!UID.test(studentUid || '') || !user || user.uid!==studentUid || user.disabled ||
      user.emailVerified!==true || user.customClaims?.institutionId!==institutionId ||
      user.customClaims?.role!=='student') throw new Error('unverified_student');
  return studentUid;
}
function validateReason(reason) {
  if (typeof reason!=='string' || reason.trim().length<10 || reason.length>1000)
    throw new Error('correction_reason_required');
  return reason.trim();
}
function validReference(value) {
  if (typeof value!=='string' || value.trim().length<8 || value.length>160 ||
      /[\x00-\x1f]/.test(value)) throw new Error('source_reference_required');
  return value.trim();
}
function planDraft(auth,input,previous,fieldId) {
  if(!input || typeof input!=='object' || Array.isArray(input) ||
      !ID.test(input.recordId||'') || !ID.test(input.disciplineId||'') ||
      !UID.test(input.studentUid||'') || !ID.test(fieldId||'') ||
      !['initial','correction','revoke'].includes(input.mode) ||
      JSON.stringify(input).length>2500 ||
      Object.keys(input).some(k=>!ALLOWED[input.mode].has(k))) throw new Error('invalid_result_payload');
  const actor=assertOfficialActor(auth,input.institutionId,'edit');
  const revision=previous?.revision||0;
  if (!Number.isSafeInteger(input.expectedRevision) || input.expectedRevision!==revision)
    throw new Error('revision_conflict');
  if (previous && (previous.institutionId!==input.institutionId ||
      previous.recordId!==input.recordId || previous.studentUid!==input.studentUid ||
      previous.disciplineId!==input.disciplineId || previous.kind!==input.kind ||
      previous.fieldId!==fieldId)) throw new Error('immutable_identity');
  if (previous?.workflowStatus==='submitted') throw new Error('result_under_review');
  if (previous?.current?.active===false) throw new Error('revoked_result_is_final');
  if (input.mode==='initial' && previous?.current) throw new Error('already_approved');
  if (input.mode!=='initial' && !previous?.current?.active) throw new Error('no_active_result_to_change');
  if (previous?.pending && previous.pending.mode!==input.mode) throw new Error('pending_mode_conflict');
  const requestedCourse=parseCourseContext(input.courseContext);
  const priorCourse=parseCourseContext(previous?.pending?.courseContext ?? previous?.courseContext);
  if(priorCourse&&input.courseContext!==undefined&&
    JSON.stringify(requestedCourse)!==JSON.stringify(priorCourse))
    throw new Error('immutable_course_identity');
  const courseContext=priorCourse || requestedCourse;
  if(input.kind==='assessment' && input.mode!=='revoke' && !courseContext)
    throw new Error('active_course_enrollment_required');
  // A pre-V6.10 published score keeps its original provenance until its linked
  // correction is approved. Editing a pending upgrade keeps the verified link.
  const upgrading=!!courseContext && !!previous?.current && !previous.courseContext;
  if(upgrading && input.mode==='revoke')throw new Error('immutable_course_identity');
  let pending;
  if(input.mode==='revoke') {
    if(!['assessment','achievement'].includes(input.kind)) throw new Error('invalid_result_payload');
    pending={mode:'revoke',reason:validateReason(input.reason)};
  } else {
    const sourceReference=validReference(input.sourceReference);
    if (previous && previous.sourceReference!==sourceReference) throw new Error('immutable_identity');
    const payload={kind:input.kind,disciplineId:input.disciplineId,
      sourceSystem:'academy_internal',sourceRecordId:input.recordId};
    if(input.kind==='assessment') {
      if(Object.hasOwn(input,'status') || Object.hasOwn(input,'completedAt')) throw new Error('invalid_result_payload');
      payload.percent=input.percent;payload.result=input.result;
    } else if(input.kind==='achievement') {
      if(Object.hasOwn(input,'percent') || Object.hasOwn(input,'result')) throw new Error('invalid_result_payload');
      payload.status=input.status;payload.completedAt=input.completedAt;
    } else throw new Error('invalid_result_payload');
    recordOfEvidence(payload);
    pending={mode:input.mode,record:payload,
      ...(input.mode==='correction'?{reason:validateReason(input.reason)}:{}),
      ...(upgrading?{courseContext}:{})};
  }
  return {schemaVersion:1,institutionId:input.institutionId,recordId:input.recordId,
    studentUid:input.studentUid,disciplineId:input.disciplineId,fieldId,kind:input.kind,
    ...(courseContext&&!upgrading?{courseContext}:{}),
    sourceReference:previous?.sourceReference || input.sourceReference || previous?.current?.sourceReference,
    revision:revision+1,workflowStatus:'draft',pending,
    current:previous?.current||null,lastEditorUid:actor,
    lastReviewerUid:previous?.lastReviewerUid||null};
}
function planDecision(auth,input,previous,now,courseVerification=null) {
  if(!previous || !input || Object.keys(input).some(k=>!['action','expectedRevision'].includes(k)) ||
      !['submit','approve','reject'].includes(input.action)) throw new Error('invalid_decision');
  const actor=assertOfficialActor(auth,previous.institutionId,input.action==='submit'?'edit':'review');
  if (!Number.isSafeInteger(input.expectedRevision) || input.expectedRevision!==previous.revision)
    throw new Error('revision_conflict');
  if (input.action==='submit' && previous.workflowStatus!=='draft' ||
      input.action!=='submit' && previous.workflowStatus!=='submitted') throw new Error('invalid_transition');
  if (input.action==='approve' && previous.lastEditorUid===actor)
    throw new Error('separation_of_duties');
  const revision=previous.revision+1;
  if(input.action==='submit') return {...previous,revision,workflowStatus:'submitted'};
  if(input.action==='reject') return {...previous,revision,workflowStatus:'draft',lastReviewerUid:actor};
  if(!/\d{4}-\d\d-\d\dT/.test(now||'') || !Number.isFinite(Date.parse(now)))
    throw new Error('server_time_required');
  const approvalAuditId=`${previous.recordId}_r${revision}`;
  const courseContext=previous.pending?.courseContext ?? previous.courseContext;
  let current;
  if(previous.pending.mode==='revoke') {
    current={...previous.current,active:false,mode:'revoke',
      approvalRevision:revision,approvalAuditId,approvedBy:actor,approvedAt:now};
  } else {
    if(previous.kind==='assessment'&&!courseContext)throw new Error('active_course_enrollment_required');
    if(courseContext&&(!courseVerification||
      !ID.test(courseVerification.enrollmentRecordId||'')||
      !Number.isSafeInteger(courseVerification.enrollmentRevision)||
      courseVerification.enrollmentRevision<3||
      !Number.isSafeInteger(courseVerification.cohortRevision)||
      courseVerification.cohortRevision<3))throw new Error('course_enrollment_not_verified');
    current={...previous.pending.record,studentUid:previous.studentUid,
      institutionId:previous.institutionId,fieldId:previous.fieldId,
      sourceReference:previous.sourceReference,mode:previous.pending.mode,active:true,
      ...(courseContext?{courseContext,courseVerification}:{}),
      approvalRevision:revision,approvalAuditId,approvedBy:actor,approvedAt:now};
  }
  return {...previous,...(courseContext?{courseContext}:{}),current,pending:null,revision,
    workflowStatus:current.active?'approved':'revoked',lastReviewerUid:actor};
}
function makeAudit({action,actorUid,before,after,at}) {
  if(!['save','submit','approve','reject'].includes(action) || !after) throw new Error('invalid_audit');
  return {action,actorUid,recordId:after.recordId,institutionId:after.institutionId,
    auditId:`${after.recordId}_r${after.revision}`,revision:after.revision,
    previousRevision:before?.revision||0,previousStatus:before?.workflowStatus||null,
    newStatus:after.workflowStatus,
    previousAuditId:before?`${before.recordId}_r${before.revision}`:null,
    digestVersion:2,digest:digestState({current:after.current}),
    // Store the approved fact, not only its hash: a correction must not erase
    // the previous score/achievement. This collection is server-only.
    approvedSnapshot:action==='approve'?after.current:null,
    reason:action==='approve'?(before?.pending?.reason||null):null,
    at};
}
function assertApprovedProvenance({institutionId,recordId,row,audit}) {
  if(!row || row.schemaVersion!==1 || row.institutionId!==institutionId ||
      row.recordId!==recordId || !row.current ||
      !['approved','revoked','submitted','draft'].includes(row.workflowStatus) ||
      row.current.institutionId!==institutionId ||
      row.current.studentUid!==row.studentUid ||
      row.current.disciplineId!==row.disciplineId ||
      row.current.fieldId!==row.fieldId || row.current.kind!==row.kind ||
      row.current.sourceReference!==row.sourceReference ||
      !isDeepStrictEqual(row.current.courseContext||null,row.courseContext||null) ||
      (row.courseContext&&(!parseCourseContext(row.courseContext)||
        !ID.test(row.current.courseVerification?.enrollmentRecordId||'')||
        !Number.isSafeInteger(row.current.courseVerification?.enrollmentRevision)||
        row.current.courseVerification.enrollmentRevision<3||
        !Number.isSafeInteger(row.current.courseVerification?.cohortRevision)||
        row.current.courseVerification.cohortRevision<3)) ||
      (!row.courseContext&&row.current.courseVerification!==undefined) ||
      typeof row.current.active!=='boolean' ||
      (row.workflowStatus==='revoked')!==(!row.current.active) ||
      row.current.sourceSystem!=='academy_internal' ||
      row.current.sourceRecordId!==recordId ||
      !Number.isSafeInteger(row.current.approvalRevision) ||
      row.current.approvalRevision<3 || row.current.approvalRevision>row.revision ||
      row.current.approvalAuditId!==`${recordId}_r${row.current.approvalRevision}` ||
      !UID.test(row.current.approvedBy||'') ||
      !audit || audit.action!=='approve' || audit.auditId!==row.current.approvalAuditId ||
      audit.revision!==row.current.approvalRevision ||
      audit.recordId!==recordId || audit.institutionId!==institutionId ||
      audit.actorUid!==row.current.approvedBy ||
      audit.newStatus!==(row.current.active?'approved':'revoked') ||
      audit.at!==row.current.approvedAt || !digestMatches(audit,audit.approvedSnapshot) ||
      !audit.approvedSnapshot || !isDeepStrictEqual(audit.approvedSnapshot,row.current)) {
    throw new Error('tampered_or_unapproved_academic_result');
  }
  recordOfEvidence(Object.fromEntries(['kind','disciplineId','sourceSystem',
    'sourceRecordId','percent','result','status','completedAt'].filter(k=>
      Object.hasOwn(row.current,k)).map(k=>[k,row.current[k]])));
  return true;
}
function projectApproved(row) {
  if(!row?.current?.active) return null;
  const current=row.current;
  return Object.fromEntries(['kind','disciplineId','sourceSystem','sourceRecordId',
    'percent','result','status','completedAt','studentUid','institutionId','fieldId',
    'courseContext','courseVerification']
    .filter(k=>Object.hasOwn(current,k)).map(k=>[k,current[k]]));
}
function assertAuditChain(row,events) {
  if(!row || !Array.isArray(events) || !Number.isSafeInteger(row.revision) ||
      row.revision<1 || row.revision>150 || events.length!==row.revision)
    throw new Error('incomplete_official_audit_chain');
  const ordered=[...events].sort((a,b)=>a.revision-b.revision);
  let lastApproved=null;
  for(let i=0;i<ordered.length;i++) {
    const event=ordered[i];
    if(event.institutionId!==row.institutionId || event.recordId!==row.recordId ||
        event.revision!==i+1 || event.previousRevision!==i ||
        event.auditId!==`${row.recordId}_r${i+1}` ||
        event.previousAuditId!==(i?`${row.recordId}_r${i}`:null) ||
        !UID.test(event.actorUid||'') ||
        !['save','submit','approve','reject'].includes(event.action))
      throw new Error('tampered_official_audit_chain');
    if(event.action==='approve') {
      if(!event.approvedSnapshot || !digestMatches(event,event.approvedSnapshot) ||
          event.approvedSnapshot.approvalRevision!==event.revision ||
          event.approvedSnapshot.approvalAuditId!==event.auditId ||
          event.approvedSnapshot.approvedBy!==event.actorUid)
        throw new Error('tampered_official_audit_chain');
      lastApproved=event.approvedSnapshot;
    } else if(event.approvedSnapshot!==null || !digestMatches(event,lastApproved)) {
      throw new Error('tampered_official_audit_chain');
    }
  }
  if(!isDeepStrictEqual(row.current,lastApproved)) throw new Error('tampered_official_audit_chain');
  return ordered;
}
module.exports={EXAM_ID_PREFIX,EXAM_SOURCE_PREFIX,assertManualRoute,planDraft,planDecision,assertOfficialActor,assertStudent,
  assertApprovedProvenance,projectApproved,makeAudit,assertAuditChain};
