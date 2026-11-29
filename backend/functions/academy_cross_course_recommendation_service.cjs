'use strict';
const R=require('./academy_cross_course_recommendation_logic.cjs');
const {runCourseProgress}=require('./academy_course_progress_transaction.cjs');
async function run({db,auth,input,verifyActor,progress=runCourseProgress}){const p=R.request(auth,input),courses=[],items=[];for(const c of p.courses){await verifyActor(auth,p.institutionId);try{const r=R.page(c,await progress({db,auth,input:{institutionId:p.institutionId,courseId:c.courseId,cohortId:c.cohortId,cursor:c.cursor,action:'page',mode:'student'}}));const {items:found,...summary}=r;courses.push(summary);items.push(...found);}catch(_){courses.push({courseId:c.courseId,cohortId:c.cohortId,status:'unavailable',scannedLessons:0,hasMore:false,nextCursor:null});}}await verifyActor(auth,p.institutionId);return {scope:'selected_course_pages_formative_recommendations',institutionId:p.institutionId,courses,items:R.rank(items),partial:courses.some(c=>c.status!=='available'||c.hasMore)};}
module.exports={run};
