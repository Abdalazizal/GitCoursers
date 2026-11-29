'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_department_enterprise_logic.cjs');
const teacher={uid:'teacher_1',token:{email_verified:true,role:'teacher',institutionId:'school_01'}};
const admin={uid:'admin_1',token:{email_verified:true,role:'admin',institutionId:'school_01'}};
const sameUidAdmin={...admin,uid:'teacher_1'};
const target={uid:'teacher_1',disabled:false,emailVerified:true,
  customClaims:{role:'teacher',institutionId:'school_01'}};
const base={institutionId:'school_01',departmentId:'dept_1',recordId:'term_1',type:'term',
  mode:'upsert',expectedRevision:0,payload:{title:'الفصل الأول',startDate:'2026-09-01',
    endDate:'2026-12-31',timeZone:'Asia/Aden'}};
test('department payloads validate dates, times and unexpected writes',()=>{
  assert.ok(L.validatePayload('term',base.payload));
  for(const p of [{...base.payload,startDate:'2026-02-30'},
    {...base.payload,timeZone:'Mars/Olympus'},
    {...base.payload,untrustedApprover:'admin_1'}])
    assert.throws(()=>L.validatePayload('term',p),/invalid_operational_payload/);
  assert.throws(()=>L.validatePayload('session',{title:'مختبر',termId:'term_1',
    cohortId:'cohort_1',staffId:'staff_1',resourceId:'lab_1',weekday:1,
    startMinute:650,endMinute:650}),/invalid_operational_payload/);
  assert.throws(()=>L.validatePayload('enrollment',{studentUid:'student_1',
    cohortId:'cohort_1',enrolledOn:'2026-09-01',sourceReference:'short'}),
  /invalid_operational_payload/);
});
test('grant is per department and cannot elevate teachers to reviewers',()=>{
  const input={institutionId:'school_01',departmentId:'dept_1',userUid:'teacher_1',
    rights:['view','schedule'],active:true,expectedRevision:0};
  const grant=L.validateGrant(input,target);
  assert.deepEqual(grant.rights,['schedule','view']);
  L.assertAccess(teacher,grant,'dept_1','schedule');
  assert.throws(()=>L.assertAccess(teacher,grant,'dept_2','schedule'),/denied/);
  assert.throws(()=>L.assertAccess(teacher,grant,'dept_1','approve'),/denied/);
  assert.throws(()=>L.validateGrant({...input,rights:['approve','view']},target),/invalid_department_grant/);
  assert.throws(()=>L.validateGrant({...input,rights:['schedule']},target),/invalid_department_grant/);
  assert.throws(()=>L.validateGrant({...input,rights:['view','view']},target),/invalid_department_grant/);
});
test('draft, submission, independent review, correction and final retirement',()=>{
  const draft=L.planSave(teacher,base,null);
  assert.equal(draft.revision,1);
  const submitted=L.planDecision(teacher,{action:'submit',expectedRevision:1},draft);
  assert.equal(submitted.current,null);
  assert.throws(()=>L.planDecision(sameUidAdmin,{action:'approve',expectedRevision:2},submitted),
    /separation_of_duties/);
  assert.throws(()=>L.planDecision(admin,{action:'approve',expectedRevision:1},submitted),
    /revision_conflict/);
  const approved=L.planDecision(admin,{action:'approve',expectedRevision:2},submitted);
  assert.equal(approved.current.title,'الفصل الأول');
  const corrected=L.planSave(teacher,{...base,expectedRevision:3,
    payload:{...base.payload,title:'الفصل المحسن'}},approved);
  assert.equal(corrected.current.title,'الفصل الأول');
  assert.equal(L.planDecision(admin,{action:'reject',expectedRevision:5},
    L.planDecision(teacher,{action:'submit',expectedRevision:4},corrected)).current.title,'الفصل الأول');
  assert.throws(()=>L.planSave(teacher,{...base,expectedRevision:3},corrected),/revision_conflict/);
  const retiredDraft=L.planSave(teacher,{...base,expectedRevision:3,mode:'retire',payload:null,
    reason:'إغلاق الفصل بعد نقل جميع الشعب والتسجيلات'},approved);
  const retiredSubmitted=L.planDecision(teacher,{action:'submit',expectedRevision:4},retiredDraft);
  const retired=L.planDecision(admin,{action:'approve',expectedRevision:5},retiredSubmitted);
  assert.equal(retired.current.active,false);
  assert.throws(()=>L.planSave(teacher,{...base,expectedRevision:6},retired),/retired_record_final/);
  assert.equal(L.auditEvent('approve',admin.uid,retiredSubmitted,retired,'2026-11-19').digest.length,64);
  const event=L.auditEvent('approve',admin.uid,retiredSubmitted,retired,'2026-11-19');
  assert.equal(L.auditMatches({...retired,updatedAt:'SERVER_TIMESTAMP'},event),true);
  assert.equal(L.auditMatches({...retired,current:{...retired.current,active:true}},event),false);
});
test('approved enrollment identities cannot silently move to another student or cohort',()=>{
  const source={...base,type:'enrollment',recordId:'enr_1',payload:{studentUid:'student_1',
    cohortId:'cohort_1',enrolledOn:'2026-09-12',sourceReference:'admission-001'}};
  const d=L.planSave(teacher,source,null);
  const done=L.planDecision(admin,{action:'approve',expectedRevision:2},
    L.planDecision(teacher,{action:'submit',expectedRevision:1},d));
  assert.throws(()=>L.planSave(teacher,{...source,expectedRevision:3,
    payload:{...source.payload,studentUid:'student_2'}},done),/enrollment_identity_immutable/);
  assert.notEqual(L.enrollmentKey('dept_1','cohort_1','student_1'),
    L.enrollmentKey('dept_2','cohort_1','student_1'));
});
test('calendar filters holidays and cancellations, reschedules and detects collisions',()=>{
  const args={from:'2026-11-02',to:'2026-11-16',
    terms:[{recordId:'term_1',startDate:'2026-11-01',endDate:'2026-11-30'}],
    holidays:[{termId:'term_1',date:'2026-11-09'}],
    sessions:[{recordId:'s1',termId:'term_1',cohortId:'cohort_1',staffId:'staff_1',
      resourceId:'room_1',weekday:1,startMinute:540,endMinute:600}],
    exceptions:[{sessionId:'s1',date:'2026-11-02',action:'move',startMinute:700,
      endMinute:760,resourceId:'room_2'},
    {sessionId:'s1',date:'2026-11-16',action:'cancel'}]};
  const events=L.calendar(args);
  assert.equal(events.length,1);
  assert.deepEqual([events[0].startMinute,events[0].resourceId,events[0].rescheduled],
    [700,'room_2',true]);
  assert.throws(()=>L.calendar({...args,to:'2027-01-01'}),/invalid_calendar_range/);
  assert.throws(()=>L.assertNoScheduleConflict([...events,{...events[0],sessionId:'s2'}]),
    /schedule_conflict/);
});
test('moved lesson appears on a new weekday even when source is outside requested window',()=>{
  const term={recordId:'term_1',startDate:'2026-11-01',endDate:'2026-12-31'};
  const session={recordId:'s1',termId:'term_1',weekday:1,cohortId:'c1',staffId:'t1',
    resourceId:'r1',startMinute:540,endMinute:600};
  const exception={sessionId:'s1',date:'2026-11-02',newDate:'2026-11-04',action:'move',
    startMinute:700,endMinute:760,reason:'نقل اللقاء إلى الأربعاء لظرف المؤسسة'};
  L.validatePayload('exception',exception);
  const data={terms:[term],holidays:[],sessions:[session],exceptions:[exception]};
  assert.equal(L.calendar({...data,from:'2026-11-02',to:'2026-11-02'}).length,0);
  const moved=L.calendar({...data,from:'2026-11-04',to:'2026-11-04'});
  assert.equal(moved.length,1);
  assert.equal(moved[0].originalDate,'2026-11-02');
  assert.equal(moved[0].date,'2026-11-04');
});
