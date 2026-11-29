'use strict';
/** Privacy-minimized, read-only academic reconciliation. Only independently
 * audited internal results are accepted by the caller. Local activity and
 * unverified imported grade rows are never included. */
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const {parseCourseContext}=require('./academy_internal_course_link.cjs');
function reconcile({institutionId,departmentId,rows,catalog,counters,results}){
  if(!Array.isArray(rows)||!Array.isArray(catalog)||!Array.isArray(counters)||
    !Array.isArray(results)||rows.length>300||catalog.length>500||
    results.length>1000||counters.length>300)throw new Error('reconciliation_limit');
  const problems=[];
  let totalIssues=0,criticalIssues=0;
  const issue=(code,entityId,severity='warning')=>{
    totalIssues++;if(severity==='critical')criticalIssues++;
    if(problems.length<120)problems.push({code,entityId,severity});
  };
  const live=[];
  for(const row of rows){
    if(row.institutionId!==institutionId||row.departmentId!==departmentId||
      typeof row.recordId!=='string'||!D.TYPES.has(row.type))
      throw new Error('reconciliation_cross_scope_record');
    if(row.current?.active===true)live.push({...row.current,recordId:row.recordId,type:row.type});
  }
  const byType=type=>live.filter(r=>r.type===type);
  const terms=new Map(byType('term').map(r=>[r.recordId,r]));
  const cohorts=new Map(byType('cohort').map(r=>[r.recordId,r]));
  const staff=new Map(byType('staff').map(r=>[r.recordId,r]));
  const resources=new Map(byType('resource').map(r=>[r.recordId,r]));
  const published=new Map(catalog.filter(row=>row.institutionId===institutionId&&
    row.status==='published').map(row=>[row.recordId,row]));
  const memberships=new Map();
  const enrollmentByCohort=new Map();
  for(const row of byType('enrollment')){
    const cohort=cohorts.get(row.cohortId);
    if(!cohort){issue('enrollment_missing_cohort',row.cohortId,'critical');continue;}
    const term=terms.get(cohort.termId);
    if(!term||!D.inDateRange(row.enrolledOn,term.startDate,term.endDate))
      issue('enrollment_outside_term',row.cohortId,'critical');
    const memberKey=`${row.cohortId}\u0000${row.studentUid}`;
    if(memberships.has(memberKey))issue('duplicate_active_member',row.cohortId,'critical');
    memberships.set(memberKey,true);
    const list=enrollmentByCohort.get(row.cohortId)||[];
    list.push(row);enrollmentByCohort.set(row.cohortId,list);
  }
  const counterById=new Map(counters.map(r=>[r.cohortId,r]));
  for(const cohort of cohorts.values()){
    const term=terms.get(cohort.termId);
    if(!term)issue('cohort_missing_term',cohort.recordId,'critical');
    const spec=published.get(cohort.specializationId);
    if(!spec||spec.type!=='discipline'||spec.departmentId!==departmentId)
      issue('cohort_specialization_unpublished',cohort.recordId,'critical');
    if(!cohort.trackId)issue('cohort_course_not_assigned',cohort.recordId);
    else{
      const track=published.get(cohort.trackId);
      if(!track||track.type!=='track'||track.parentId!==cohort.specializationId)
        issue('cohort_course_unpublished',cohort.recordId,'critical');
    }
    const count=enrollmentByCohort.get(cohort.recordId)?.length||0;
    if(count>cohort.capacityStudents)issue('cohort_capacity_exceeded',cohort.recordId,'critical');
    const saved=counterById.get(cohort.recordId);
    if((saved||count>0)&&(!saved||saved.departmentId!==departmentId||saved.activeEnrolled!==count))
      issue('cohort_counter_mismatch',cohort.recordId,'critical');
  }
  const weekly=new Map();
  try{T.conflictInSchedule(rows);}catch(error){
    if(error.message==='schedule_conflict')issue('approved_schedule_conflict',departmentId,'critical');
    else throw error;
  }
  for(const session of byType('session')){
    const cohort=cohorts.get(session.cohortId),term=terms.get(session.termId);
    const teacher=staff.get(session.staffId),resource=resources.get(session.resourceId);
    if(!cohort||!term||cohort.termId!==session.termId)
      issue('session_missing_cohort_term',session.recordId,'critical');
    if(!teacher||!['teacher','head'].includes(teacher.role))
      issue('session_missing_teacher',session.recordId,'critical');
    if(!resource||!['classroom','lab','online'].includes(resource.kind))
      issue('session_missing_resource',session.recordId,'critical');
    if(cohort?.trackId&&session.trackId&&session.trackId!==cohort.trackId)
      issue('session_course_mismatch',session.recordId,'critical');
    const trackId=session.trackId||cohort?.trackId;
    if(trackId){
      const track=published.get(trackId);
      if(!track||track.type!=='track'||track.parentId!==cohort?.specializationId)
        issue('session_course_unpublished',session.recordId,'critical');
    }else issue('session_course_not_assigned',session.recordId);
    if(resource?.kind!=='online'&&resource&&cohort&&
      (enrollmentByCohort.get(cohort.recordId)?.length||0)>resource.capacityStudents)
      issue('scheduled_room_under_capacity',session.recordId,'critical');
    weekly.set(session.staffId,(weekly.get(session.staffId)||0)+
      (session.endMinute-session.startMinute));
  }
  for(const [staffId,minutes] of weekly){
    const teacher=staff.get(staffId);
    if(teacher&&minutes>teacher.weeklyCapacityHours*60)
      issue('teacher_over_capacity',staffId,'critical');
  }
  const plans=new Map(byType('plan').map(r=>[r.recordId,r]));
  for(const plan of [...byType('plan'),...byType('review')]){
    if(plan.ownerStaffId&&!staff.has(plan.ownerStaffId))
      issue('operational_owner_missing',plan.recordId,'critical');
    if(plan.type==='plan'){
      const term=plan.termId?terms.get(plan.termId):null;
      const cohort=plan.cohortId?cohorts.get(plan.cohortId):null;
      if(plan.termId&&!term||plan.cohortId&&(!cohort||cohort.termId!==plan.termId))
        issue('plan_links_invalid',plan.recordId,'critical');
      if(term&&(plan.startDate<term.startDate||plan.endDate>term.endDate))
        issue('plan_outside_term',plan.recordId,'critical');
    }
    if(plan.type==='review'&&plan.planId&&!plans.has(plan.planId))
      issue('review_plan_missing',plan.recordId,'critical');
  }
  let matchingResults=0,ambiguousResults=0,unmatchedResults=0;
  let coursePreciseResults=0,legacyUnboundResults=0;
  const courseOutcomes=new Map([...cohorts].map(([id])=>[id,{
    students:new Set(),assessments:0,passed:0,achievements:0,scoreTotal:0}]));
  const allSpecIds=new Set(catalog.filter(c=>c.institutionId===institutionId&&
    c.type==='discipline'&&c.departmentId===departmentId).map(c=>c.recordId));
  for(const result of results){
    if(result.institutionId!==institutionId||result.sourceSystem!=='academy_internal'||
      !result.studentUid||!result.disciplineId||!['assessment','achievement'].includes(result.kind))
      throw new Error('untrusted_reconciliation_result');
    if(!allSpecIds.has(result.disciplineId))continue;
    const precise=parseCourseContext(result.courseContext);
    if(precise){
      const cohort=cohorts.get(precise.cohortId);
      const track=published.get(precise.trackId);
      if(precise.departmentId!==departmentId||!cohort||
        cohort.specializationId!==result.disciplineId||cohort.trackId!==precise.trackId||
        !track||track.type!=='track'||track.parentId!==result.disciplineId||
        !result.courseVerification||!Number.isSafeInteger(result.courseVerification.enrollmentRevision)||
        result.courseVerification.enrollmentRevision<3){
        unmatchedResults++;issue('result_course_scope_invalid',result.disciplineId,'critical');
        continue;
      }
      const member=(enrollmentByCohort.get(cohort.recordId)||[]).find(e=>
        e.studentUid===result.studentUid&&e.recordId===result.courseVerification.enrollmentRecordId);
      if(!member){
        unmatchedResults++;issue('result_course_enrollment_inactive',result.disciplineId,'critical');
        continue;
      }
      matchingResults++;coursePreciseResults++;
      const stats=courseOutcomes.get(cohort.recordId);
      stats.students.add(result.studentUid);
      if(result.kind==='assessment'){
        if(typeof result.percent!=='number'||!Number.isFinite(result.percent)||
          result.percent<0||result.percent>100||!['passed','failed'].includes(result.result))
          throw new Error('untrusted_reconciliation_result');
        stats.assessments++;stats.passed+=result.result==='passed'?1:0;
        stats.scoreTotal+=result.percent;
      }else stats.achievements++;
      continue;
    }
    legacyUnboundResults++;
    issue('result_course_unbound',result.disciplineId);
    const matches=[...cohorts.values()].filter(c=>c.specializationId===result.disciplineId&&
      (enrollmentByCohort.get(c.recordId)||[]).some(e=>e.studentUid===result.studentUid));
    if(matches.length===1)matchingResults++;
    else if(matches.length>1){ambiguousResults++;issue('result_ambiguous_cohort',result.disciplineId);}
    else{unmatchedResults++;issue('result_without_active_enrollment',result.disciplineId,'critical');}
  }
  return {scope:'independently_audited_internal_academic_results_only',
    externalSISVerified:false,externalLMSVerified:false,
    counts:{cohorts:cohorts.size,studentsEnrolled:byType('enrollment').length,
      teachingSessions:byType('session').length,approvedStaff:staff.size,
      availableResources:resources.size,internalResultsMatched:matchingResults,
      internalResultsUnmatched:unmatchedResults,internalResultsAmbiguous:ambiguousResults,
      internalResultsCoursePrecise:coursePreciseResults,
      internalResultsLegacyUnbound:legacyUnboundResults,
      criticalIssues,totalIssues},
    courseOutcomes:[...courseOutcomes].map(([cohortId,stats])=>({
      cohortId,trackId:cohorts.get(cohortId).trackId||null,
      status:stats.students.size===0?'unavailable':
        stats.students.size<5?'suppressed':'available',
      metrics:stats.students.size<5?null:{students:stats.students.size,
        assessments:stats.assessments,passedAssessments:stats.passed,
        achievements:stats.achievements,averageScore:stats.assessments?
          Math.round(stats.scoreTotal/stats.assessments*100)/100:null},
    })),
    complete:totalIssues<=120,issues:problems};
}
module.exports={reconcile};
