'use strict';
/** Institutional course-week governance. Weekly visibility governs the week
 * planner only. Actual lesson/assignment access remains enforced by the unit
 * policies and admission checks on their own trusted endpoints. */
const crypto=require('node:crypto');
const {identifier,ID,INST}=require('./academy_units_logic.cjs');
function validProgramDate(v){if(typeof v!=='string'||!/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(v)||v.startsWith('0000'))return false;const d=new Date(`${v}T00:00:00Z`);return !Number.isNaN(d.getTime())&&d.toISOString().slice(0,10)===v;}
const LIMIT=104,LINK_LIMIT=24;
const MODES=new Set(['draft','published','hidden','scheduled','archived']);
function key(courseId,weekId){return crypto.createHash('sha256').update(`${identifier(courseId)}|${identifier(weekId)}`).digest('hex');}
function stamp(row){const r=JSON.stringify([row.weekId,row.unitId,row.order,row.title,row.outcome,
  row.startOn,row.endOn,row.mode,row.targetSeconds,row.points,row.lessonIds,
  !!row.requiresPreviousWeek,row.previousWeekId||'']);
  return crypto.createHash('sha256').update(r).digest('hex');}
function canonical(week,course){
  if(!week||typeof week!=='object'||Array.isArray(week)||
    !Array.isArray(course?.outline))throw Error('invalid_week_plan');
  const unitId=identifier(week.unitId),weekId=identifier(week.weekId);
  if(!course.outline.some(u=>u.id===unitId))throw Error('week_unknown_unit');
  const order=week.order,title=week.title,outcome=week.outcome??'',
    mode=week.mode,startOn=week.startOn??'',endOn=week.endOn??'',
    targetSeconds=week.targetSeconds,points=week.points??0,links=week.lessonIds??[],
    requiresPreviousWeek=week.requiresPreviousWeek??false,previousWeekId=week.previousWeekId??'';
  if(!Number.isSafeInteger(order)||order<1||order>LIMIT||!MODES.has(mode)||
    typeof title!=='string'||title.trim().length<3||title.length>160||
    typeof outcome!=='string'||outcome.length>400||
    !Number.isSafeInteger(targetSeconds)||targetSeconds<0||targetSeconds>604800||
    !Number.isSafeInteger(points)||points<0||points>1000||
    !Array.isArray(links)||links.length>LINK_LIMIT||
    links.some(x=>typeof x!=='string'||!ID.test(x))||new Set(links).size!==links.length||
    typeof requiresPreviousWeek!=='boolean'||
    (requiresPreviousWeek&&(!ID.test(previousWeekId)||previousWeekId===weekId))||
    (!requiresPreviousWeek&&previousWeekId!==''))
    throw Error('invalid_week_plan');
  if(Boolean(startOn)!==Boolean(endOn)||
    (mode==='scheduled'&&(!startOn||!endOn)))throw Error('invalid_week_dates');
  if(startOn){
    if(!validProgramDate(startOn)||!validProgramDate(endOn))throw Error('invalid_week_dates');
    const days=(Date.parse(`${endOn}T00:00:00Z`)-Date.parse(`${startOn}T00:00:00Z`))/86400000;
    if(days<1||days>7)throw Error('invalid_week_dates');
  }
  return {weekId,unitId,order,title:title.trim(),outcome:outcome.trim(),
    mode,startOn,endOn,targetSeconds,points,lessonIds:links.slice(),
    requiresPreviousWeek,previousWeekId};
}
function weekStateDigest(row){return crypto.createHash('sha256').update(JSON.stringify([row.recordId,row.courseId,row.institutionId,row.revision,stamp(row.week),row.links.map(x=>[x.id,x.revision,x.unitId,x.status])])).digest('hex');}
function checkWeek(row,courseId,inst){
  if(!row||row.courseId!==courseId||row.institutionId!==inst||
    row.recordId!==key(courseId,row.week?.weekId)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    row.planDigest!==stamp(row.week)||row.stateDigest!==weekStateDigest(row)||!MODES.has(row.week?.mode)||
    !Array.isArray(row.links)||row.links.length!==row.week.lessonIds.length||
    row.links.some((r,i)=>r.id!==row.week.lessonIds[i]||
      !ID.test(r.id)||!Number.isSafeInteger(r.revision)||r.revision<1||
      r.unitId!==row.week.unitId))throw Error('week_integrity_failed');
  return row;
}
function requestDigest(row){return crypto.createHash('sha256').update(JSON.stringify([
  row.recordId,row.institutionId,row.courseId,row.weekId,row.baseWeekRevision,
  row.baseCourseRevision,row.requestedByUid,row.reason,stamp(row.week)
])).digest('hex');}
function checkRequest(row,inst,courseId,id){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.courseId!==courseId||
    !ID.test(row.requestedByUid||'')||!ID.test(row.weekId||'')||
    !['submitted','approved','rejected','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>2||
    !Number.isSafeInteger(row.baseWeekRevision)||row.baseWeekRevision<0||
    !Number.isSafeInteger(row.baseCourseRevision)||row.baseCourseRevision<1||
    typeof row.reason!=='string'||row.reason.length<8||row.reason.length>600||
    row.planDigest!==stamp(row.week)||row.week.weekId!==row.weekId||
    row.requestDigest!==requestDigest(row))
    throw Error('week_request_integrity_failed');
  return row;
}
function open(row,date=new Date()){
  const w=row.week||row;
  if(w.mode==='published')return !w.startOn||
    (date.getTime()>=Date.parse(`${w.startOn}T00:00:00Z`)&&
    date.getTime()<Date.parse(`${w.endOn}T00:00:00Z`));
  return w.mode==='scheduled'&&!!w.startOn&&
    date.getTime()>=Date.parse(`${w.startOn}T00:00:00Z`)&&
    date.getTime()<Date.parse(`${w.endOn}T00:00:00Z`);
}
function checkConflicts(target,rows,excluded){
  if(rows.length>LIMIT)throw Error('week_count_limit');
  if(target.requiresPreviousWeek&&target.mode!=='archived'){
    const previous=rows.find(r=>r.week.weekId===target.previousWeekId);
    if(!previous||previous.week.mode==='archived'||previous.week.order>=target.order)
      throw Error('week_prerequisite_invalid');
  }
  for(const row of rows){
    if(row.week.weekId!==excluded&&row.week.requiresPreviousWeek&&
      row.week.previousWeekId===target.weekId&&
      (target.mode==='archived'||target.order>=row.week.order))
      throw Error('week_plan_breaks_prerequisites');
  }
  for(const row of rows){
    if(row.week.weekId===excluded||row.week.mode==='archived')continue;
    if(target.mode!=='archived'&&(row.week.order===target.order||
      row.week.lessonIds.some(id=>target.lessonIds.includes(id))))
      throw Error('week_plan_conflict');
    if(target.mode!=='archived'&&target.startOn&&row.week.startOn&&
      target.startOn<row.week.endOn&&row.week.startOn<target.endOn)
      throw Error('week_date_overlap');
  }
}
function publicWeek(row){const w=row.week;
  return {...w,revision:row.revision,lessonCount:w.lessonIds.length,
    publishedLessonCount:row.links.filter(x=>x.status==='published').length};}
module.exports={LIMIT,LINK_LIMIT,ID,INST,identifier,key,stamp,weekStateDigest,requestDigest,canonical,checkWeek,checkRequest,open,checkConflicts,publicWeek};
