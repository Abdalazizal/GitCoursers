'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {reconcile}=require('../functions/academy_department_reconciliation_logic.cjs');
const institutionId='school_01',departmentId='dept_1';
const live=(recordId,type,current)=>({recordId,type,institutionId,departmentId,
  current:{...current,active:true}});
const catalog=[
  {recordId:'spec_1',type:'discipline',departmentId,institutionId,status:'published'},
  {recordId:'track_1',type:'track',parentId:'spec_1',institutionId,status:'published'},
];
const rows=[
  live('term_1','term',{startDate:'2026-09-01',endDate:'2026-12-31'}),
  live('cohort_1','cohort',{title:'أ',termId:'term_1',specializationId:'spec_1',
    trackId:'track_1',capacityStudents:3}),
  live('staff_1','staff',{role:'teacher',weeklyCapacityHours:3}),
  live('resource_1','resource',{kind:'lab',capacityStudents:3}),
  live('enroll_1','enrollment',{studentUid:'student_1',cohortId:'cohort_1',
    enrolledOn:'2026-09-02'}),
  live('session_1','session',{termId:'term_1',cohortId:'cohort_1',
    staffId:'staff_1',resourceId:'resource_1',trackId:'track_1',
    startMinute:540,endMinute:600}),
];
const counters=[{cohortId:'cohort_1',departmentId,activeEnrolled:1}];
const result={institutionId,studentUid:'student_1',disciplineId:'spec_1',
  sourceSystem:'academy_internal',kind:'assessment'};
const input={institutionId,departmentId,rows,catalog,counters,results:[result]};
test('one cohort, course, enrolled student and independently audited-result projection reconcile',()=>{
  const report=reconcile(input);
  assert.equal(report.issues.some(i=>i.code==='result_course_unbound'),true);
  assert.equal(report.counts.studentsEnrolled,1);
  assert.equal(report.counts.internalResultsMatched,1);
  assert.equal(report.counts.internalResultsCoursePrecise,0);
  assert.equal(report.counts.internalResultsLegacyUnbound,1);
  assert.equal(report.externalLMSVerified,false);
  assert.equal(report.externalSISVerified,false);
});
test('pinned course results match one approved enrollment and never resolve heuristically',()=>{
  const precise={...result,courseContext:{departmentId,cohortId:'cohort_1',trackId:'track_1'},
    courseVerification:{cohortRevision:3,enrollmentRevision:3,enrollmentRecordId:'enroll_1'},
    percent:88,result:'passed'};
  const report=reconcile({...input,results:[precise]});
  assert.deepEqual(report.issues,[]);
  assert.equal(report.counts.internalResultsCoursePrecise,1);
  assert.equal(report.courseOutcomes[0].status,'suppressed');
  assert.equal(report.courseOutcomes[0].metrics,null);
  const wrong=reconcile({...input,results:[{...precise,courseContext:{...precise.courseContext,
    trackId:'track_2'}}]});
  assert.equal(wrong.counts.internalResultsUnmatched,1);
  assert.equal(wrong.issues[0].code,'result_course_scope_invalid');
  const withdrawn=reconcile({...input,rows:rows.filter(r=>r.type!=='enrollment'),
    results:[precise]});
  assert.equal(withdrawn.counts.internalResultsUnmatched,1);
  assert.equal(withdrawn.issues.some(i=>i.code==='result_course_enrollment_inactive'),true);
});
test('five different students enable privacy-safe cohort outcome aggregates',()=>{
  const enrollmentRows=Array.from({length:5},(_,i)=>live(`enroll_${i}`,'enrollment',{
    studentUid:`student_${i}`,cohortId:'cohort_1',enrolledOn:'2026-09-02'}));
  const results=enrollmentRows.map((r,i)=>({...result,studentUid:r.current.studentUid,
    courseContext:{departmentId,cohortId:'cohort_1',trackId:'track_1'},
    courseVerification:{enrollmentRecordId:r.recordId,enrollmentRevision:3,cohortRevision:3},
    percent:60+i*10,result:i===0?'failed':'passed'}));
  const report=reconcile({...input,rows:[...rows.filter(r=>r.type!=='enrollment')
    .map(r=>r.type==='cohort'?{...r,current:{...r.current,capacityStudents:5}}:r),
    ...enrollmentRows],counters:[{cohortId:'cohort_1',departmentId,activeEnrolled:5}],results});
  assert.equal(report.courseOutcomes[0].status,'available');
  assert.deepEqual(report.courseOutcomes[0].metrics,{students:5,assessments:5,
    passedAssessments:4,achievements:0,averageScore:80});
  assert.equal(JSON.stringify(report).includes('student_'),false);
});
test('unmatched official results, drifted counters, impossible room and unpublished course alert',()=>{
  const modified=rows.map(r=>r.recordId==='cohort_1'?{
    ...r,current:{...r.current,trackId:'not_published',capacityStudents:0}}:r);
  const weakRoom=modified.map(r=>r.recordId==='resource_1'?{
    ...r,current:{...r.current,capacityStudents:0}}:r);
  const report=reconcile({...input,rows:weakRoom,counters:[{...counters[0],activeEnrolled:3}],
    results:[{...result,studentUid:'other_student'}]});
  assert.equal(report.counts.internalResultsMatched,0);
  assert.equal(report.counts.internalResultsUnmatched,1);
  for(const code of ['cohort_course_unpublished','cohort_capacity_exceeded',
    'cohort_counter_mismatch','scheduled_room_under_capacity',
    'result_without_active_enrollment'])
    assert.equal(report.issues.some(i=>i.code===code),true,code);
});
test('older unpinned cohorts report course gap without pretending course linkage',()=>{
  const report=reconcile({...input,rows:rows.map(r=>r.recordId==='cohort_1'?{
    ...r,current:{...r.current,trackId:undefined}}:r)});
  assert.equal(report.counts.criticalIssues,0);
  assert.equal(report.issues.some(i=>i.code==='cohort_course_not_assigned'),true);
});
test('ambiguous same-specialization enrollments cannot be attributed to one cohort',()=>{
  const more=[...rows,live('cohort_2','cohort',{termId:'term_1',specializationId:'spec_1',
    trackId:'track_1',capacityStudents:3}),
  live('enroll_2','enrollment',{studentUid:'student_1',cohortId:'cohort_2',enrolledOn:'2026-09-03'})];
  const report=reconcile({...input,rows:more,counters:[...counters,
    {cohortId:'cohort_2',departmentId,activeEnrolled:1}]});
  assert.equal(report.counts.internalResultsAmbiguous,1);
  assert.equal(report.issues.some(i=>i.code==='result_ambiguous_cohort'),true);
});
test('reject cross-institution rows and unofficial result projections fail closed',()=>{
  assert.throws(()=>reconcile({...input,rows:[{...rows[0],institutionId:'school_02'}]}),
    /reconciliation_cross_scope_record/);
  assert.throws(()=>reconcile({...input,results:[{...result,sourceSystem:'local_quiz'}]}),
    /untrusted_reconciliation_result/);
});
