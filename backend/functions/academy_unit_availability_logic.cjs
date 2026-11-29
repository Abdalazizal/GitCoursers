'use strict';
/** Institution governed visibility of a unit. This is NOT an attendance, grade or completion record.
 * Published legacy lessons without a gate keep legacy public-to-institution visibility.
 * Date windows use UTC midnight, with an exclusive end date.
 */
const {createHash}=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const INST=/^[A-Za-z0-9_-]{3,80}$/;
function identifier(value,pattern=ID){
  if(typeof value!=='string'||!pattern.test(value))throw Error('invalid_identifier');
  return value;
}
function key(courseId,unitId){
  return createHash('sha256').update(`${identifier(courseId)}|${identifier(unitId)}`).digest('hex');
}
function utcDay(value){
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value)||value.startsWith('0000'))
    throw Error('invalid_unit_date');
  const date=new Date(`${value}T00:00:00.000Z`);
  if(!Number.isFinite(date.getTime())||date.toISOString().slice(0,10)!==value)
    throw Error('invalid_unit_date');
  return date;
}
function profile(input){
  const mode=input?.mode;
  if(!['open','hidden','scheduled'].includes(mode))throw Error('invalid_unit_mode');
  const startOn=mode==='scheduled'?input.startOn:'';
  const endOn=mode==='scheduled'?input.endOn:'';
  if(mode==='scheduled'){
    const start=utcDay(startOn),end=utcDay(endOn);
    if(start>=end||end.getTime()-start.getTime()>366*86400000)
      throw Error('invalid_unit_window');
  }else if((input.startOn??'')!==''||(input.endOn??'')!==''){
    throw Error('invalid_unit_window');
  }
  return {mode,startOn,endOn};
}
function fingerprint(row){
  const data=[row.courseId,row.unitId,row.mode,row.startOn,row.endOn,
    row.baseCourseRevision,row.baseGateRevision,row.requestedByUid,row.reason];
  if(Object.hasOwn(row,'requiresPrevious'))data.push(row.requiresPrevious,row.previousUnitId||'',row.hideTitle);
  return createHash('sha256').update(JSON.stringify(data)).digest('hex');
}
function proposal(input,uid,course,existing){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>1400)
    throw Error('invalid_unit_availability_request');
  identifier(input.institutionId,INST);
  identifier(input.courseId);identifier(input.unitId);identifier(uid);
  if(!course||course.type!=='course'||course.recordId!==input.courseId||
    course.institutionId!==input.institutionId||course.status!=='published'||
    !Array.isArray(course.outline)||!course.outline.some(u=>u.id===input.unitId))
    throw Error('unit_course_unavailable');
  if(!Number.isSafeInteger(input.expectedCourseRevision)||
    course.revision!==input.expectedCourseRevision)throw Error('revision_conflict');
  const previous=existing?checkPolicy(existing,input.courseId,input.unitId,input.institutionId):null;
  if(input.expectedGateRevision!==(previous?.revision||0))throw Error('revision_conflict');
  const next=profile(input);
  const index=course.outline.findIndex(x=>x.id===input.unitId);
  const requiresPrevious=input.requiresPrevious===undefined?!!previous?.requiresPrevious:input.requiresPrevious;
  const hideTitle=input.hideTitle===undefined?!!previous?.hideTitle:input.hideTitle;
  if(typeof requiresPrevious!=='boolean'||typeof hideTitle!=='boolean'||
    (requiresPrevious&&index===0))throw Error('invalid_unit_requirement');
  const previousUnitId=requiresPrevious?course.outline[index-1].id:'';
  const current=previous?{mode:previous.mode,startOn:previous.startOn,endOn:previous.endOn,
    requiresPrevious:!!previous.requiresPrevious,hideTitle:!!previous.hideTitle}:
    {mode:'open',startOn:'',endOn:'',requiresPrevious:false,hideTitle:false};
  if(JSON.stringify({...next,requiresPrevious,hideTitle})===JSON.stringify(current))
    throw Error('unit_gate_unchanged');
  const reason=input.reason?.trim();
  if(typeof reason!=='string'||reason.length<8||reason.length>400)
    throw Error('unit_gate_reason_required');
  const row={institutionId:input.institutionId,courseId:input.courseId,
    unitId:input.unitId,requestedByUid:uid,reason,
    baseCourseRevision:course.revision,baseGateRevision:previous?.revision||0,
    ...next,requiresPrevious,previousUnitId,hideTitle,status:'submitted',revision:1};
  return {...row,digest:fingerprint(row)};
}
function checkPolicy(row,courseId,unitId,inst){
  if(!row||row.courseId!==courseId||row.unitId!==unitId||
    row.institutionId!==inst||row.key!==key(courseId,unitId)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    typeof row.lastReviewerUid!=='string'||!ID.test(row.lastReviewerUid))
    throw Error('unit_gate_integrity_failed');
  profile(row);
  if(row.requiresPrevious!==undefined && (typeof row.requiresPrevious!=='boolean'||
    typeof row.hideTitle!=='boolean'||(row.requiresPrevious&&!ID.test(row.previousUnitId||''))))
    throw Error('unit_gate_integrity_failed');
  return row;
}
function checkRequest(row,requestId,inst){
  if(!row||row.recordId!==requestId||row.institutionId!==inst||
    !ID.test(row.courseId||'')||!ID.test(row.unitId||'')||
    !ID.test(row.requestedByUid||'')||!['submitted','approved','rejected','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>2||!Number.isSafeInteger(row.baseCourseRevision)||
    !Number.isSafeInteger(row.baseGateRevision)||row.baseGateRevision<0||
    typeof row.reason!=='string'||row.reason.length<8||row.reason.length>400||
    row.digest!==fingerprint(row))throw Error('unit_gate_request_integrity_failed');
  profile(row);
  if(row.requiresPrevious!==undefined && (typeof row.requiresPrevious!=='boolean'||
    typeof row.hideTitle!=='boolean'||(row.requiresPrevious&&!ID.test(row.previousUnitId||''))))
    throw Error('unit_gate_request_integrity_failed');
  return row;
}
function gateSnapshot(policy){
  if(!policy)return {mode:'open',requiresPrevious:false,hideTitle:false};
  const extra={requiresPrevious:!!policy.requiresPrevious,
    previousUnitId:policy.previousUnitId||'',hideTitle:!!policy.hideTitle};
  if(policy.mode==='scheduled')return {mode:'scheduled',
    openAt:utcDay(policy.startOn),closeAt:utcDay(policy.endOn),...extra};
  return {mode:policy.mode,...extra};
}
function effectiveGate(lesson,course){
  const map=course?.unitAccess;
  if(map!==undefined && (typeof map!=='object'||Array.isArray(map)))
    throw Error('unit_access_integrity_failed');
  if(map && Object.hasOwn(map,lesson?.unitId))return map[lesson.unitId];
  return lesson?.unitGate;
}
function previousUnitId(lesson,course){
  const gate=effectiveGate(lesson,course);
  if(!gate?.requiresPrevious)return null;
  const index=course?.outline?.findIndex(u=>u.id===lesson.unitId)??-1;
  if(index<=0||gate.previousUnitId!==course.outline[index-1].id)
    throw Error('unit_prerequisite_integrity_failed');
  return gate.previousUnitId;
}
function epochMillis(value){
  if(value instanceof Date)return value.getTime();
  if(value&&typeof value.toDate==='function')return value.toDate().getTime();
  return NaN;
}
function isOpen(gate,at=new Date()){
  if(!gate)return true; // legacy published lessons
  if(gate.mode==='open')return true;
  if(gate.mode!=='scheduled')return false;
  const time=epochMillis(at),start=epochMillis(gate.openAt),end=epochMillis(gate.closeAt);
  return Number.isFinite(time)&&Number.isFinite(start)&&Number.isFinite(end)&&
    start<end&&time>=start&&time<end;
}
function assertOpen(lesson,at=new Date(),course=null){
  if(!isOpen(effectiveGate(lesson,course),at))throw Error('unit_not_available');
}
module.exports={identifier,ID,INST,key,utcDay,profile,fingerprint,proposal,
  checkPolicy,checkRequest,gateSnapshot,effectiveGate,previousUnitId,isOpen,assertOpen};
