'use strict';
/** V6.58: safe handoff of imported curriculum parts to their ORIGINAL
 * independent governance engines. No imported row can grant publication. */
const Unit=require('./academy_units_logic.cjs');
const Week=require('./academy_week_control_logic.cjs');
const Skill=require('./academy_competencies_logic.cjs');
const Gate=require('./academy_prerequisite_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const TYPES=new Set(['unit','week','skill','prerequisite']);
const SAFE_KEYS={
 unit:['type','recordId','courseId','title','outcome','durationSeconds'],
 week:['type','recordId','courseId','week'],
 skill:['type','recordId','courseId','profile'],
 prerequisite:['type','recordId','courseId','profile']
};
function normalize(entry){
  if(!entry||Array.isArray(entry)||typeof entry!=='object'||!TYPES.has(entry.type)||
     !ID.test(entry.recordId||'')||!ID.test(entry.courseId||'')||
     Object.keys(entry).some(k=>!SAFE_KEYS[entry.type].includes(k))||
     JSON.stringify(entry).length>18000)throw Error('curriculum_specialized_invalid_record');
  const r={type:entry.type,recordId:entry.recordId,courseId:entry.courseId};
  if(entry.type==='unit'){
    if(typeof entry.title!=='string'||entry.title.trim().length<3||entry.title.length>160||
      typeof entry.outcome!=='string'||entry.outcome.length>400||
      /[|\n\r]/.test(entry.title+entry.outcome)||
      !Number.isSafeInteger(entry.durationSeconds)||entry.durationSeconds<0||
      entry.durationSeconds>10000000)throw Error('curriculum_specialized_invalid_unit');
    return {...r,title:entry.title.trim(),outcome:entry.outcome.trim(),durationSeconds:entry.durationSeconds};
  }
  if(entry.type==='week'){
    if(entry.recordId!==entry.week?.weekId||entry.week?.mode!=='draft'||
       (entry.week?.lessonIds||[]).length)throw Error('curriculum_specialized_week_must_be_draft');
    // Full date/unit/parent checks happen inside original Week.propose.
    if(typeof entry.week?.title!=='string'||entry.week.title.trim().length<3||
      !ID.test(entry.week.unitId||''))throw Error('curriculum_specialized_invalid_week');
    return {...r,week:{weekId:entry.recordId,unitId:entry.week.unitId,
      order:entry.week.order,title:entry.week.title.trim(),outcome:entry.week.outcome??'',
      mode:'draft',startOn:entry.week.startOn??'',endOn:entry.week.endOn??'',
      targetSeconds:entry.week.targetSeconds??0,points:entry.week.points??0,
      lessonIds:[],requiresPreviousWeek:entry.week.requiresPreviousWeek??false,
      previousWeekId:entry.week.previousWeekId??''}};
  }
  if(entry.type==='skill')return {...r,profile:Skill.profile(entry.profile)};
  if(!/^pr_[A-Za-z0-9_-]{22}$/.test(entry.recordId))throw Error('curriculum_specialized_invalid_policy');
  const p=Gate.profile(entry.profile);
  if(p.replacesPolicyId)throw Error('curriculum_specialized_no_direct_replacement');
  return {...r,profile:p};
}
async function targetExists(tx,root,row){
  if(row.type==='unit'){
    const doc=await tx.get(root.collection('academy_catalog').doc(row.courseId));
    return doc.exists&&(doc.data()?.outline||[]).some(u=>u.id===row.recordId);
  }
  if(row.type==='week')return (await tx.get(root.collection('academy_course_weeks')
    .doc(Week.key(row.courseId,row.recordId)))).exists;
  const collection=row.type==='skill'?'academy_competencies':'academy_prerequisite_policies';
  return (await tx.get(root.collection(collection).doc(row.recordId))).exists;
}
async function apply({db,tx,root,row,auth,serverTimestamp}){
  const bridged={collection:name=>db.collection(name),runTransaction:fn=>fn(tx)};
  if(await targetExists(tx,root,row))throw Error('curriculum_import_target_exists');
  if(row.type==='unit'){
    const snap=await tx.get(root.collection('academy_catalog').doc(row.courseId));
    const course=Unit.checkCourse(snap.exists?snap.data():null,root.id,row.courseId);
    if(course.status!=='published')throw Error('curriculum_specialized_course_not_published');
    const outline=[...course.outline,{id:row.recordId,title:row.title,outcome:row.outcome,
      durationSeconds:row.durationSeconds}];
    const result=await require('./academy_units_transaction.cjs').proposeUnitPlan({
      db:bridged,auth,input:{institutionId:root.id,courseId:row.courseId,
        expectedCourseRevision:course.revision,reason:'استيراد مؤسسي: طلب إضافة وحدة بعد مراجعة ملف المصدر',outline},
      serverTimestamp});
    return {requestId:result.requestId,type:'unit',status:'submitted_for_separate_review'};
  }
  if(row.type==='week'){
    const snap=await tx.get(root.collection('academy_catalog').doc(row.courseId));
    if(!snap.exists||snap.data()?.status!=='published')throw Error('curriculum_specialized_course_not_published');
    const result=await require('./academy_week_control_transaction.cjs').propose({
      db:bridged,auth,input:{institutionId:root.id,courseId:row.courseId,
        expectedCourseRevision:snap.data().revision,expectedWeekRevision:0,week:row.week,
        reason:'استيراد مؤسسي: مراجعة أسبوع أكاديمي قبل اعتماده'},serverTimestamp});
    return {requestId:result.requestId,type:'week',status:'submitted_for_separate_review'};
  }
  if(row.type==='skill'){
    const result=await require('./academy_competencies_transaction.cjs').run({
      db:bridged,auth,input:{institutionId:root.id,courseId:row.courseId,action:'save',
        competencyId:row.recordId,expectedRevision:0,profile:row.profile},serverTimestamp});
    return {recordId:row.recordId,type:'skill',status:result.status};
  }
  const result=await require('./academy_prerequisite_transaction.cjs').run({
    db:bridged,auth,input:{institutionId:root.id,courseId:row.courseId,action:'save',
      policyId:row.recordId,expectedRevision:0,profile:row.profile},serverTimestamp});
  return {recordId:row.recordId,type:'prerequisite',status:result.status};
}
module.exports={TYPES,normalize,targetExists,apply};
