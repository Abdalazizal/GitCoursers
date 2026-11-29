'use strict';
/** V6.41.3: academic lesson operations contracts. No official student results. */
const U=require('./academy_units_logic.cjs');
const W=require('./academy_workflow_logic.cjs');
const PAGE=25, HISTORY_PAGE=30, IMPACT_LIMIT=100;
const STATES=new Set(['draft','submitted','published']);
function actor(input,auth){
  const inst=U.identifier(input?.institutionId,U.INST);
  const courseId=U.identifier(input?.courseId);
  W.assertActor(auth,inst,'edit');
  return {inst,courseId};
}
function check(row,id,inst,courseId,course){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.parentId!==courseId||
    row.type!=='lesson'||!STATES.has(row.status)||!Number.isSafeInteger(row.revision)||
    row.revision<1||typeof row.title!=='string'||!row.title.trim()||
    typeof row.description!=='string'||
    !Array.isArray(row.prerequisites)||!Array.isArray(row.contentBlocks))
    throw Error('lesson_record_integrity_failed');
  W.lessonProfile(row);
  if(row.unitId&&!course.outline.some(u=>u.id===row.unitId))
    throw Error('lesson_unit_missing');
  return row;
}
function overview(row){
  return {id:row.recordId,title:row.title,description:row.description,
    status:row.status,revision:row.revision,unitId:row.unitId,
    sequence:row.sequence,durationSeconds:row.durationSeconds,
    prerequisitesCount:row.prerequisites.length,blocksCount:row.contentBlocks.length,
    textCount:row.contentBlocks.filter(b=>b.kind==='text').length,
    externalCount:row.contentBlocks.filter(b=>b.kind!=='text').length,
    lastEditorUid:row.lastEditorUid||null,lastReviewerUid:row.lastReviewerUid||null};
}
function metrics(rows){
  const summary={loadedLessons:rows.length,drafts:0,submitted:0,published:0,
    plannedSeconds:0,contentBlocks:0,textBlocks:0,externalBlocks:0,unassigned:0,
    prerequisiteLinks:0,byUnit:[]};
  const units=new Map();
  for(const r of rows){const o=overview(r);summary[r.status]++;
    summary.plannedSeconds+=o.durationSeconds;summary.contentBlocks+=o.blocksCount;
    summary.textBlocks+=o.textCount;summary.externalBlocks+=o.externalCount;
    summary.prerequisiteLinks+=o.prerequisitesCount;
    if(!o.unitId)summary.unassigned++;
    const key=o.unitId||'__unassigned__';
    if(!units.has(key))units.set(key,{unitId:key,lessons:0,plannedSeconds:0,published:0});
    const group=units.get(key);group.lessons++;group.plannedSeconds+=o.durationSeconds;
    if(r.status==='published')group.published++;
  }
  summary.byUnit=[...units.values()];return summary;
}
const csvEscape=require('./safe_csv.cjs').cell;
function csv(rows){const headers=['id','title','status','unitId','sequence','durationSeconds',
  'revision','prerequisitesCount','blocksCount','textCount','externalCount'];
  return '\uFEFF'+[headers,...rows.map(r=>{const o=overview(r);return headers.map(k=>o[k]??'');})]
    .map(a=>a.map(csvEscape).join(',')).join('\r\n');}
function contentChecks(data,course){
  const issues=[];
  let lesson=null;
  try{lesson=W.lessonProfile(data);}catch(e){issues.push(String(e.message||e));}
  if(typeof data.title!=='string'||data.title.trim().length<2||data.title.length>180)
    issues.push('lesson_title_required');
  if(typeof data.description!=='string'||data.description.length>3000)
    issues.push('lesson_description_invalid');
  if(!lesson)return issues;
  if(!lesson.unitId||!course.outline.some(u=>u.id===lesson.unitId))issues.push('lesson_unit_missing');
  if(!lesson.sequence||!lesson.durationSeconds||!lesson.contentBlocks.length)
    issues.push('lesson_not_ready');
  return issues;
}
function auditRow(row,id,inst,lessonId){
  if(!row||row.recordId!==lessonId||row.institutionId!==inst||
    !['edit','submit','approve','reject','unit_lesson_move','unit_lesson_transfer'].includes(row.action)||
    !Number.isSafeInteger(row.newRevision)||row.newRevision<1||
    typeof row.actorUid!=='string'||!U.ID.test(row.actorUid)||
    typeof row.digest!=='string'||!/^[a-f0-9]{64}$/.test(row.digest))
    throw Error('lesson_audit_integrity_failed');
  return {eventId:id,action:row.action,actorUid:row.actorUid,
    previousRevision:row.previousRevision??0,newRevision:row.newRevision,
    previousStatus:row.previousStatus||null,newStatus:row.newStatus||null};
}
module.exports={PAGE,HISTORY_PAGE,IMPACT_LIMIT,actor,check,overview,metrics,csv,contentChecks,auditRow};
