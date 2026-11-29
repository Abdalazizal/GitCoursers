'use strict';
/** Read-only bounded formative analytics for a COURSE, never official course completion. */
const {buildActivity}=require('./academy_learning_activity_logic.cjs');
const PAGE=2;
const SCOPE='course_formative_evidence_only_not_completion_attendance_grades_or_certificates';
function digestLessonActivity(lesson,assignmentRows,quizRows,role){
  if(!lesson||typeof lesson.recordId!=='string'||!lesson.recordId||
      typeof lesson.title!=='string'||!lesson.title.trim()||
      typeof lesson.unitId!=='string'||!lesson.unitId||
      !Number.isSafeInteger(lesson.sequence)||lesson.sequence<1)
    throw new Error('course_lesson_integrity_failed');
  const activity=buildActivity(assignmentRows,quizRows);
  const m=activity.metrics;
  return {lessonId:lesson.recordId,title:lesson.title,unitId:lesson.unitId,
    sequence:lesson.sequence,durationSeconds:lesson.durationSeconds||0,
    metrics:role==='student'?m:{publishedAssignments:m.publishedAssignments,
      publishedQuizzes:m.publishedQuizzes,totalPublishedActivities:m.totalPublishedActivities},
    // Employee views are workload only. No student-specific evidence or scores.
    nextSteps:role==='student'?activity.nextSteps.map(x=>({...x,lessonId:lesson.recordId})):[],
    practiceBestPercentageSum:role==='student'?quizRows.reduce((sum,x)=>sum+(x.status==='attempted'?x.bestPercentage:0),0):0,
    scope:role==='student'?'student_formative_evidence':'staff_published_workload_only'};
}
function formativeRecognition(metrics){
  const {participatedActivities:p,publishedActivities:t,lessonsAllActivitiesParticipated:l}=metrics;
  if(![p,t,l].every(n=>Number.isSafeInteger(n)&&n>=0)||p>t||l>p)
    throw Error('course_recognition_integrity_failed');
  const badges=[];
  if(p>0)badges.push('first_participation');
  if(l>0)badges.push('all_activities_in_a_lesson');
  if(t>0&&p===t)badges.push('all_loaded_activities');
  return {scope:'private_formative_loaded_page_only',points:p*10,badges};
}
function pageResponse({course,lessons,hasMore,mode,nextCursor,cohortId}){
  if(!Array.isArray(lessons)||lessons.length>PAGE||typeof hasMore!=='boolean'||
    (hasMore&&(!nextCursor||typeof nextCursor!=='string'))||
    (!hasMore&&nextCursor!==null))throw new Error('course_page_integrity_failed');
  const count=lessons.length;
  const totals=lessons.reduce((acc,x)=>{
    acc.publishedActivities+=x.metrics.totalPublishedActivities;
    acc.publishedAssignments+=x.metrics.publishedAssignments;
    acc.publishedQuizzes+=x.metrics.publishedQuizzes;
    if(mode==='student'){
      acc.participatedActivities+=x.metrics.participatedActivities;
      if(x.metrics.participatedActivities>0)acc.lessonsWithParticipation++;
      if(x.metrics.totalPublishedActivities>0&&
         x.metrics.participatedActivities===x.metrics.totalPublishedActivities)
        acc.lessonsAllActivitiesParticipated++;
      if(x.metrics.attemptedQuizzes>0){
        // Average over quiz attempts is calculated from individual result rows,
        // not by averaging rounded per-lesson averages.
        acc.practiceBestPercentageSum+=x.practiceBestPercentageSum||0;
        acc.practiceBestPercentageCount+=x.metrics.attemptedQuizzes;
      }
    }
    return acc;
  },{publishedActivities:0,publishedAssignments:0,publishedQuizzes:0,
    participatedActivities:0,lessonsWithParticipation:0,
    lessonsAllActivitiesParticipated:0,practiceBestPercentageSum:0,
    practiceBestPercentageCount:0});
  // Aggregate values in each page are EXACT FOR THIS PAGE, not the entire course.
  return {courseId:course.recordId,courseTitle:course.title,cohortId:mode==='student'?cohortId:null,
    mode,scope:SCOPE,pageSize:PAGE,pageCount:count,hasMore,nextCursor,
    pageMetrics:totals,...(mode==='student'?{recognition:formativeRecognition(totals)}:{}),lessons:lessons.map(({practiceBestPercentageSum,...row})=>row),
    ...(hasMore&&count<PAGE?{cursorScope:'scanned_catalog_page'}:{}),
    paginationNotice:'only_loaded_page_not_entire_course'};
}
module.exports={PAGE,SCOPE,digestLessonActivity,pageResponse,formativeRecognition};
