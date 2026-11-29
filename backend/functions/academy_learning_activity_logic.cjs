'use strict';
/** A bounded, evidence-only, FORMATIVE learner activity view. NOT LMS completion. */
const ALLOWED_ASSIGNMENT=new Set(['submitted','returned','reviewed']);
function clampActivity(items,kind){
  if(!Array.isArray(items)||items.length>(kind==='assignment'?40:25))
    throw new Error('activity_items_limit');
  const ids=new Set();
  return items.map(row=>{
    if(!row||typeof row.id!=='string'||!row.id||ids.has(row.id)||
      typeof row.title!=='string'||!row.title.trim()||row.title.length>160)
      throw new Error('activity_item_integrity_failed');
    ids.add(row.id);
    if(kind==='assignment'){
      if(!['not_started','submitted','returned','reviewed'].includes(row.status)||
        !Number.isSafeInteger(row.attempts)||row.attempts<0||row.attempts>3||
        (row.status==='not_started'&&row.attempts!==0)||
        (row.status!=='not_started'&&row.attempts===0))
        throw new Error('activity_item_integrity_failed');
      return {id:row.id,title:row.title,kind,status:row.status,
        attempts:row.attempts,dueOn:row.dueOn||''};
    }
    if(!['not_started','attempted'].includes(row.status)||
      !Number.isSafeInteger(row.attempts)||row.attempts<0||row.attempts>3||
      !Number.isSafeInteger(row.bestPercentage)||row.bestPercentage<0||
      row.bestPercentage>100||(row.status==='not_started'&&row.attempts!==0)||
      (row.status==='attempted'&&row.attempts===0))
      throw new Error('activity_item_integrity_failed');
    return {id:row.id,title:row.title,kind,status:row.status,
      attempts:row.attempts,bestPercentage:row.status==='attempted'?row.bestPercentage:null,
      dueOn:row.dueOn||''};
  });
}
function buildActivity(assignmentRows,quizRows){
  const assignments=clampActivity(assignmentRows,'assignment');
  const quizzes=clampActivity(quizRows,'quiz');
  const as=assignments.filter(x=>x.status!=='not_started');
  const qs=quizzes.filter(x=>x.status==='attempted');
  const total=assignments.length+quizzes.length,participated=as.length+qs.length;
  const next=[
    ...assignments.filter(x=>x.status==='returned'),
    ...assignments.filter(x=>x.status==='not_started'),
    ...quizzes.filter(x=>x.status==='not_started'),
  ].slice(0,4).map(x=>({id:x.id,kind:x.kind,title:x.title,
    reason:x.status==='returned'?'needs_revision':'not_started'}));
  return {metrics:{publishedAssignments:assignments.length,
    submittedAssignments:assignments.filter(x=>x.status==='submitted').length,
    returnedAssignments:assignments.filter(x=>x.status==='returned').length,
    reviewedAssignments:assignments.filter(x=>x.status==='reviewed').length,
    publishedQuizzes:quizzes.length,attemptedQuizzes:qs.length,
    totalPublishedActivities:total,participatedActivities:participated,
    participationPercent:total?Math.round(100*participated/total):null,
    // Mean only over attempted QUIZZES; not over unattempted quizzes, not an official grade.
    averageBestPracticePercent:qs.length?Math.round(qs.reduce((n,x)=>n+x.bestPercentage,0)/qs.length):null},
    assignments,quizzes,nextSteps:next,
    scope:'formative_activity_only_not_attendance_completion_grades_or_certificates'};
}
module.exports={buildActivity};
