'use strict';
/** Reviewed publication windows for individual lessons. Access is the logical
 * intersection of the live unit policy, approved lesson publication and this
 * per-lesson window. Dates are UTC, start-inclusive/end-exclusive. */
const {createHash}=require('node:crypto');
const G=require('./academy_unit_availability_logic.cjs');
function profile(input){
  const mode=input?.mode;
  if(!['open','hidden','scheduled'].includes(mode))throw Error('invalid_lesson_gate_mode');
  const startOn=mode==='scheduled'?input.startOn:'',
    endOn=mode==='scheduled'?input.endOn:'';
  if(mode==='scheduled'){
    const start=G.utcDay(startOn),end=G.utcDay(endOn);
    if(start>=end||end.getTime()-start.getTime()>366*86400000)
      throw Error('invalid_lesson_gate_window');
  }else if((input?.startOn??'')!==''||(input?.endOn??'')!=='')
    throw Error('invalid_lesson_gate_window');
  return {mode,startOn,endOn};
}
function snapshot(data){const p=profile(data);
  return p.mode==='scheduled'?{mode:'scheduled',openAt:G.utcDay(p.startOn),
    closeAt:G.utcDay(p.endOn)}:{mode:p.mode};}
function current(lesson){const g=lesson?.lessonVisibility;
  if(g===undefined)return {mode:'open',startOn:'',endOn:''};
  if(!g||!['open','hidden','scheduled'].includes(g.mode))
    throw Error('lesson_gate_integrity_failed');
  if(g.mode!=='scheduled')return {mode:g.mode,startOn:'',endOn:''};
  const a=g.openAt instanceof Date?g.openAt:g.openAt?.toDate?.();
  const b=g.closeAt instanceof Date?g.closeAt:g.closeAt?.toDate?.();
  if(!a||!b||!Number.isFinite(a.getTime())||!Number.isFinite(b.getTime()))
    throw Error('lesson_gate_integrity_failed');
  return {mode:g.mode,startOn:a.toISOString().slice(0,10),
    endOn:b.toISOString().slice(0,10)};
}
function digest(data){return createHash('sha256').update(JSON.stringify([
  data.institutionId,data.courseId,data.lessonId,data.requestedByUid,
  data.baseLessonRevision,data.baseCourseRevision,data.baseGateRevision,
  data.reason,data.mode,data.startOn,data.endOn])).digest('hex');}
function checkRequest(row,id,inst,courseId){
  if(!row||row.recordId!==id||row.institutionId!==inst||
    row.courseId!==courseId||!G.ID.test(row.lessonId||'')||
    !G.ID.test(row.requestedByUid||'')||
    !Number.isSafeInteger(row.baseLessonRevision)||row.baseLessonRevision<1||
    !Number.isSafeInteger(row.baseCourseRevision)||row.baseCourseRevision<1||
    !Number.isSafeInteger(row.baseGateRevision)||row.baseGateRevision<0||
    !['submitted','approved','rejected','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>2||
    typeof row.reason!=='string'||row.reason.length<8||row.reason.length>400||
    row.digest!==digest(row))throw Error('lesson_gate_request_integrity_failed');
  profile(row);return row;
}
function isAvailable(lesson,course,at=new Date()){
  return lesson?.status==='published'&&G.isOpen(G.effectiveGate(lesson,course),at)&&
    G.isOpen(lesson.lessonVisibility,at);
}
function assertAvailable(lesson,course,at=new Date()){
  if(!isAvailable(lesson,course,at))throw Error('lesson_not_available');
}
module.exports={profile,snapshot,current,digest,checkRequest,isAvailable,assertAvailable};
