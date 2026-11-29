'use strict';
/** Changes to the course outline are independently approved and versioned.
 * Units retain stable IDs because lesson and completion records refer to them.
 */
const crypto=require('node:crypto');
const {courseProfile,assertActor}=require('./academy_workflow_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const INST=/^[A-Za-z0-9_-]{3,80}$/;
const LIMIT=100;
function identifier(value,pattern=ID){
  if(typeof value!=='string'||!pattern.test(value))throw new Error('invalid_identifier');
  return value;
}
function digest(outline){
  if(!Array.isArray(outline))throw new Error('invalid_unit_outline');
  // Firestore may return map keys in a different order: use canonical fields.
  const canonical=outline.map(unit=>[unit?.id,unit?.title,unit?.outcome,
    unit?.durationSeconds]);
  return crypto.createHash('sha256').update(JSON.stringify(canonical)).digest('hex');
}
function normalizedOutline(course,proposed){
  if(!Array.isArray(proposed)||proposed.length>LIMIT)throw new Error('invalid_unit_outline');
  // Reuse the same schema as existing catalog and lesson consumers.
  const parsed=courseProfile({...course,outline:proposed});
  for(const unit of parsed.outline) {
    // A single-line editor can round trip this representation losslessly.
    if(/[|\n\r]/.test(unit.title)||/[|\n\r]/.test(unit.outcome))
      throw new Error('invalid_unit_delimiter');
  }
  return parsed;
}
function checkCourse(row,inst,id){
  if(!row||row.type!=='course'||row.institutionId!==inst||row.recordId!==id||
    !['draft','published'].includes(row.status)||!Number.isSafeInteger(row.revision)||row.revision<1||
    !Array.isArray(row.outline)||row.outline.length>LIMIT)
    throw new Error('unit_course_unavailable');
  return row;
}
function prepareProposal({input,auth,course}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>30000)throw new Error('invalid_unit_request');
  const inst=identifier(input.institutionId,INST),id=identifier(input.courseId);
  const actor=assertActor(auth,inst,'edit');
  checkCourse(course,inst,id);
  if(auth.token.role==='teacher' && course.lastEditorUid!==actor)
    throw new Error('permission_denied');
  if(!Number.isSafeInteger(input.expectedCourseRevision)||
    input.expectedCourseRevision!==course.revision)throw new Error('revision_conflict');
  if(typeof input.reason!=='string'||input.reason.trim().length<5||
    input.reason.trim().length>500)throw new Error('unit_reason_required');
  const parsed=normalizedOutline(course,input.outline);
  if(digest(parsed.outline)===digest(course.outline))throw new Error('no_unit_changes');
  const oldIds=new Set(course.outline.map(x=>x.id));
  const newIds=new Set(parsed.outline.map(x=>x.id));
  const removed=[...oldIds].filter(id=>!newIds.has(id));
  return {schemaVersion:1,courseId:id,institutionId:inst,requestedByUid:actor,
    status:'submitted',revision:1,reason:input.reason.trim(),
    baseCourseRevision:course.revision,baseOutlineDigest:digest(course.outline),
    proposedOutline:parsed.outline,proposedOutlineDigest:digest(parsed.outline),
    proposedSeconds:parsed.plannedSeconds,removedUnitIds:removed};
}
function checkProposal(row,id,inst,courseId){
  if(!row||row.schemaVersion!==1||row.recordId!==id||row.institutionId!==inst||
    row.courseId!==courseId||!ID.test(row.requestedByUid||'')||
    !['submitted','approved','rejected','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>2||
    !Number.isSafeInteger(row.baseCourseRevision)||row.baseCourseRevision<1||
    typeof row.reason!=='string'||row.reason.length<5||row.reason.length>500||
    !/^[a-f0-9]{64}$/.test(row.baseOutlineDigest||'')||
    !/^[a-f0-9]{64}$/.test(row.proposedOutlineDigest||'')||
    !Array.isArray(row.proposedOutline)||row.proposedOutline.length>LIMIT||
    !Array.isArray(row.removedUnitIds)||row.removedUnitIds.some(x=>!ID.test(x))||
    !Number.isSafeInteger(row.proposedSeconds)||row.proposedSeconds<0||
    digest(row.proposedOutline)!==row.proposedOutlineDigest)
    throw new Error('unit_request_integrity_failed');
  return row;
}
function checkDecision({input,auth,request}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>1400)throw new Error('invalid_unit_decision');
  const inst=identifier(input.institutionId,INST);
  const courseId=identifier(input.courseId),requestId=identifier(input.requestId);
  const action=input.action;
  if(!['approve','reject','cancel'].includes(action))throw new Error('invalid_unit_decision');
  if(action==='reject'&&(typeof input.decisionReason!=='string'||
      input.decisionReason.trim().length<5||input.decisionReason.length>500))
    throw new Error('unit_rejection_reason_required');
  const actor=assertActor(auth,inst,action==='cancel'?'edit':'review');
  checkProposal(request,requestId,inst,courseId);
  if(request.status!=='submitted'||!Number.isSafeInteger(input.expectedRevision)||
    request.revision!==input.expectedRevision)throw new Error('revision_conflict');
  if(action==='cancel' ? actor!==request.requestedByUid : actor===request.requestedByUid)
    throw new Error('separation_of_duties');
  return {actor,action,inst,courseId,requestId,
    decisionReason:action==='reject'?input.decisionReason.trim():''};
}
module.exports={LIMIT,ID,INST,digest,normalizedOutline,checkCourse,prepareProposal,
  checkProposal,checkDecision,identifier};
