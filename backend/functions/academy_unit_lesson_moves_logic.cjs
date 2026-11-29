'use strict';
/** Reviewed intra-course lesson relocation: preserve lesson ID, never official results. */
const {createHash}=require('node:crypto');
const {assertActor}=require('./academy_workflow_logic.cjs');
const {identifier,INST,ID,checkCourse}=require('./academy_units_logic.cjs');
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const HEX=/^[a-f0-9]{64}$/;
function revision(value){if(!Number.isSafeInteger(value)||value<1)throw Error('invalid_revision');return value;}
function checkLesson(row,inst,courseId,lessonId){
  if(!row||row.type!=='lesson'||row.recordId!==lessonId||
      row.institutionId!==inst||row.parentId!==courseId||
      !['draft','published'].includes(row.status)||
      !Number.isSafeInteger(row.revision)||row.revision<1||
      !ID.test(row.unitId||'')||!Number.isSafeInteger(row.sequence)||
      row.sequence<1||row.sequence>100||!Array.isArray(row.prerequisites))
    throw Error('unit_lesson_unavailable');
  return row;
}
function hash(row){
  return createHash('sha256').update(JSON.stringify([
    row.institutionId,row.courseId,row.lessonId,row.requestedByUid,
    row.baseLessonRevision,row.baseCourseRevision,row.fromUnitId,row.fromSequence,
    row.toUnitId,row.toSequence,row.reason
  ])).digest('hex');
}
function checkRequest(row,id,inst,courseId){
  if(!row||row.schemaVersion!==1||row.recordId!==id||row.institutionId!==inst||
    row.courseId!==courseId||!ID.test(row.lessonId||'')||
    !UID.test(row.requestedByUid||'')||
    !['submitted','approved','rejected','cancelled'].includes(row.status)||
    ![1,2].includes(row.revision)||
    !Number.isSafeInteger(row.baseLessonRevision)||row.baseLessonRevision<1||
    !Number.isSafeInteger(row.baseCourseRevision)||row.baseCourseRevision<1||
    !ID.test(row.fromUnitId||'')||!ID.test(row.toUnitId||'')||
    !Number.isSafeInteger(row.fromSequence)||row.fromSequence<1||row.fromSequence>100||
    !Number.isSafeInteger(row.toSequence)||row.toSequence<1||row.toSequence>100||
    typeof row.reason!=='string'||row.reason.length<5||row.reason.length>500||
    !HEX.test(row.digest||'')||row.digest!==hash(row))throw Error('unit_move_integrity_failed');
  return row;
}
function propose(input,auth,course,lesson){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>1500)
    throw Error('invalid_unit_move');
  const inst=identifier(input.institutionId,INST),courseId=identifier(input.courseId),
    lessonId=identifier(input.lessonId),toUnitId=identifier(input.toUnitId);
  const actor=assertActor(auth,inst,'edit');
  checkCourse(course,inst,courseId);checkLesson(lesson,inst,courseId,lessonId);
  if(course.status!=='published')throw Error('unit_course_not_published');
  if(auth.token.role==='teacher' && lesson.lastEditorUid!==actor)
    throw Error('permission_denied');
  if(revision(input.expectedCourseRevision)!==course.revision||
    revision(input.expectedLessonRevision)!==lesson.revision)throw Error('revision_conflict');
  if(!course.outline.some(u=>u.id===lesson.unitId)||
    !course.outline.some(u=>u.id===toUnitId))throw Error('unit_not_found');
  if(!Number.isSafeInteger(input.toSequence)||input.toSequence<1||input.toSequence>100)
    throw Error('invalid_unit_sequence');
  if(lesson.unitId===toUnitId&&lesson.sequence===input.toSequence)
    throw Error('no_unit_move');
  if(typeof input.reason!=='string'||input.reason.trim().length<5||
      input.reason.length>500)throw Error('unit_move_reason_required');
  // Keeping prerequisite edges intact when a lesson moves requires migrating the graph.
  // This workflow refuses any prerequisites/dependents instead of leaving broken references.
  if(lesson.prerequisites.length)throw Error('unit_move_has_prerequisites');
  const row={schemaVersion:1,institutionId:inst,courseId,lessonId,
    requestedByUid:actor,status:'submitted',revision:1,
    baseLessonRevision:lesson.revision,baseCourseRevision:course.revision,
    fromUnitId:lesson.unitId,fromSequence:lesson.sequence,
    toUnitId,toSequence:input.toSequence,reason:input.reason.trim()};
  return {...row,digest:hash(row)};
}
function decide(input,auth,request){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>1200)
    throw Error('invalid_unit_move');
  const inst=identifier(input.institutionId,INST),courseId=identifier(input.courseId),
    requestId=identifier(input.requestId);
  const action=input.action;
  if(!['approve','reject','cancel'].includes(action))throw Error('invalid_unit_move');
  const actor=assertActor(auth,inst,action==='cancel'?'edit':'review');
  checkRequest(request,requestId,inst,courseId);
  if(request.status!=='submitted'||input.expectedRevision!==request.revision)
    throw Error('revision_conflict');
  if(action==='cancel' ? request.requestedByUid!==actor : request.requestedByUid===actor)
    throw Error('separation_of_duties');
  if(action==='reject'&&
    (typeof input.decisionReason!=='string'||input.decisionReason.trim().length<5||
      input.decisionReason.length>500))throw Error('unit_move_rejection_reason_required');
  return {actor,action,inst,courseId,requestId,
    decisionReason:action==='reject'?input.decisionReason.trim():''};
}
function checkSiblings(docs,request){
  if(docs.length>300)throw Error('unit_lesson_index_limit');
  for(const snap of docs){
    const row=snap.data();
    if(row.type!=='lesson'||row.institutionId!==request.institutionId||
      row.parentId!==request.courseId||row.recordId===request.lessonId)continue;
    if(row.unitId===request.toUnitId&&row.sequence===request.toSequence)
      throw Error('duplicate_lesson_sequence');
    if(Array.isArray(row.prerequisites)&&row.prerequisites.includes(request.lessonId))
      throw Error('unit_move_has_dependents');
  }
}
module.exports={propose,decide,checkRequest,checkLesson,checkSiblings,hash,ID,INST,UID};
