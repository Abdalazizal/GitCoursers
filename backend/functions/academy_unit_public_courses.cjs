'use strict';
const G=require('./academy_unit_availability_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
/** Public-description projection for institutional students. No hidden unit labels. */
async function listPublicCourses({db,input,auth}){
  const inst=G.identifier(input?.institutionId,G.INST);
  const programId=G.identifier(input?.programId);
  L.member(auth,inst,['student']);
  const cursor=input.cursor==null?null:G.identifier(input.cursor);
  const root=db.collection('institutions').doc(inst);
  let q=root.collection('academy_catalog').where('parentId','==',programId)
    .where('type','==','course').where('status','==','published').orderBy('__name__');
  if(cursor)q=q.startAfter(cursor);
  const PAGE=20,read=await q.limit(PAGE+1).get(),docs=read.docs.slice(0,PAGE);
  const items=[];
  for(const doc of docs){
    const c=doc.data();
    if(c.institutionId!==inst||c.recordId!==doc.id||c.parentId!==programId||
      !Array.isArray(c.outline)||c.outline.length>100)throw Error('public_course_integrity_failed');
    const privateOutline=c.outline.some(u=>c.unitAccess?.[u.id]?.hideTitle===true);
    const outline=c.outline.map(u=>{
      G.identifier(u.id);
      const gate=c.unitAccess?.[u.id];
      return gate?.hideTitle?{id:u.id,title:'وحدة غير معلنة',
        outcome:'تفاصيل هذه الوحدة غير منشورة',durationSeconds:u.durationSeconds}:
        {id:u.id,title:u.title,outcome:u.outcome,durationSeconds:u.durationSeconds};
    });
    items.push({recordId:c.recordId,type:'course',status:'published',parentId:c.parentId,
      institutionId:inst,title:c.title,description:privateOutline?'بعض الوحدات غير معلنة حاليًا':c.description,courseCode:c.courseCode,
      entryRequirements:privateOutline?'':c.entryRequirements,
      learningOutcomes:privateOutline?['مخرجات تفصيلية تُعرض حسب الصلاحيات']:c.learningOutcomes,
      instructors:c.instructors,level:c.level,deliveryMode:c.deliveryMode,
      completionPercent:c.completionPercent,plannedSeconds:c.plannedSeconds,outline});
  }
  return {items,nextCursor:read.size>PAGE?docs.at(-1)?.id:null,
    hasMore:read.size>PAGE,scope:'institutional_course_catalog_redacted'};
}
module.exports={listPublicCourses};
