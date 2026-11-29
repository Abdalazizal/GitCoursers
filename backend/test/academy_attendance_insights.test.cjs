'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const L=require('../functions/academy_attendance_insights_logic.cjs');
const base={institutionId:'school_01',departmentId:'dept_1',
  from:'2026-11-01',to:'2026-11-30'};
function sheet(i,{status='approved',currentActive=true,cohortId='cohort_1',
  date='2026-11-17',statusByStudent}={}){
  const entries=Array.from({length:6},(_,j)=>({studentUid:`student_${j+1}`,
    status:statusByStudent?.[j]??(j===0?'absent':j===1?'late':'present')}));
  return {recordId:`attendance_${i}`,institutionId:'school_01',departmentId:'dept_1',
    sessionId:'session_1',date,revision:3,workflowStatus:status,
    current:{active:currentActive,entries,
      occurrence:{cohortId}}};
}
test('period and scope validation rejects impossible dates and unbounded report windows',()=>{
  for(const payload of [{...base,to:'2026-02-30'},
    {...base,to:'2027-03-31'}, {...base,from:'2026-12-01'},
    {...base,pageSize:1000}, {...base,format:'xlsx'},
    {...base,ignoreConstraints:true}])
    assert.throws(()=>L.request(payload));
  assert.equal(L.request({...base,pageSize:30,format:'csv'}).pageSize,30);
});
test('partial page aggregation deduplicates students across multiple approved sheets',()=>{
  const results=L.calc([sheet(1),sheet(2),sheet(3)]);
  assert.equal(results.cohorts[0].uniqueObservedStudents,6);
  assert.equal(results.cohorts[0].classes,3);
  assert.equal(results.cohorts[0].absent,3);
  assert.equal(results.cohorts[0].late,3);
  assert.equal(results.cohorts[0].attendanceRate,83.33);
  assert.equal(results.studentsRequiringReview[0].studentUid,'student_1');
});
test('excused do not count against observed attendance-rate denominator',()=>{
  const values=sheet(1,{statusByStudent:['present','late','excused',
    'excused','absent','present']});
  const g=L.calc([values]).cohorts[0];
  assert.equal(g.attendanceRate,75);
  assert.equal(g.denominator,'recorded_present_late_absent_excludes_excused');
});
test('pending correction preserves last approved snapshot but not pending forged entries',()=>{
  const row=sheet(1,{status:'submitted'});
  row.pending={entries:Array(6).fill({studentUid:'forged',status:'present'})};
  const data=L.calc([row]);
  assert.equal(data.states.approvedPendingReview,1);
  assert.equal(data.cohorts[0].absent,1);
  assert.equal(data.cohorts[0].present,4);
});
test('revoked and draft-unapproved records cannot inflate student participation',()=>{
  const data=L.calc([sheet(1,{status:'revoked',currentActive:false}),
    sheet(2,{status:'draft',currentActive:false})]);
  assert.equal(data.states.revoked,1);
  assert.equal(data.states.awaitingApproval,1);
  assert.equal(data.approvedSheetsCounted,0);
  assert.equal(data.cohorts.length,0);
});
test('small observed cohorts suppress class statistics and student identifiers',()=>{
  const row=sheet(1);
  row.current.entries=row.current.entries.slice(0,4);
  const result=L.calc([row]);
  assert.deepEqual(result.cohorts[0].status,'suppressed');
  assert.equal(result.studentsRequiringReview.length,0);
  assert.equal(result.daily.length,0);
  assert.equal(Object.hasOwn(result.cohorts[0],'absent'),false);
});
test('session and daily summaries reflect only verified approved snapshot rows',()=>{
  const output=L.calc([sheet(1),sheet(2,{date:'2026-11-18'})]);
  assert.equal(output.sessions.length,1);
  assert.equal(output.sessions[0].classes,2);
  assert.equal(output.daily.length,2);
  assert.equal(output.daily[0].date,'2026-11-17');
});
test('date and cohort filters do not secretly conflate separate schools or sessions',()=>{
  const list=[sheet(1),sheet(2,{date:'2026-10-12'}),
    sheet(3,{cohortId:'cohort_2'})];
  assert.equal(L.rowsForPage(list,{...base,cohortId:'cohort_1'}).length,1);
  assert.equal(L.rowsForPage(list,{...base,sessionId:'session_2'}).length,0);
});
test('forged roster duplicate, scope mismatch and invalid revisions fail closed',()=>{
  const row=sheet(1);
  row.current.entries[1].studentUid=row.current.entries[0].studentUid;
  assert.throws(()=>L.verified(row,'school_01','dept_1',row.recordId),
    /attendance_insights_integrity_failed/);
  const other=sheet(2);
  assert.throws(()=>L.verified(other,'school_02','dept_1',other.recordId));
  assert.throws(()=>L.verified(other,'school_01','dept_1','another_doc'));
  other.revision=0;
  assert.throws(()=>L.verified(other,'school_01','dept_1',other.recordId));
});
test('CSV exports only summaries and neutralizes Excel-like values',()=>{
  const r=sheet(1);r.sessionId='=HYPERLINK(\"evil\")';
  const data=L.csv([r],{firstId:r.recordId,lastId:r.recordId,
    nextCursor:'next_cursor',isComplete:false});
  assert.ok(data.startsWith('\ufeff'));
  assert.match(data,/PAGE_ONLY_NOT_INSTITUTION_COMPLETE/);
  assert.match(data,/"'=HYPERLINK/);
  assert.ok(!data.includes('student_1'));
  assert.match(data,/next_cursor/);
});
test('large page-local synthetic sample stays bounded and never invents full enrollment',()=>{
  const many=Array.from({length:50},(_,i)=>sheet(i,{date:
    `2026-11-${String(1+i%25).padStart(2,'0')}`}));
  const result=L.calc(many);
  assert.equal(result.approvedSheetsCounted,50);
  assert.equal(result.cohorts[0].uniqueObservedStudents,6);
  assert.match(result.scope,/page_not_sis/);
  assert.equal(Object.hasOwn(result,'allRegisteredStudents'),false);
});
