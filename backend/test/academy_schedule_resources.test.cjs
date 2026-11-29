'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const R=require('../functions/academy_schedule_resources.cjs');
const S=require('../functions/academy_daily_schedule_logic.cjs');
const week={startOn:'2026-11-23',endOn:'2026-11-30'};
const slot=(id,rest={})=>({id,startSecond:32400,endSecond:36000,visible:true,
  staffId:'staff_1',cohortId:'',resourceId:'',...rest});
const plan=(slots,rest={})=>({mode:'published',timezone:'Asia/Aden',
  days:Array.from({length:7},(_,day)=>({day,enabled:true,slots:day===0?slots:[]})),
  exceptions:[],...rest});
test('resource ids incorporate institution, type, identifier and calendar day',()=>{
  const a=R.ledgerId('inst_1','staff','staff_1','2026-11-23');
  assert.notEqual(a,R.ledgerId('inst_2','staff','staff_1','2026-11-23'));
  assert.notEqual(a,R.ledgerId('inst_1','cohort','staff_1','2026-11-23'));
  assert.notEqual(a,R.ledgerId('inst_1','staff','staff_1','2026-11-24'));
});
test('no calendar period is necessary when no official resources are bound',()=>{
  assert.deepEqual(R.occurrences(plan([slot('a',{staffId:''})]),{},'hash','course'),[]);
  assert.throws(()=>R.occurrences(plan([slot('a')]),{},'hash','course'),
    /schedule_resource_dates_required/);
});
test('date exceptions replace default weekday bookings and closed days produce none',()=>{
  const initial=plan([slot('a')]);
  const overridden=plan([slot('a')],{exceptions:[{date:'2026-11-23',closed:false,
    slots:[slot('b',{startSecond:40000})]}]});
  const closed=plan([slot('a')],{exceptions:[{date:'2026-11-23',closed:true,slots:[]}]});
  assert.equal(R.occurrences(initial,week,'hash','course')[0].slotId,'a');
  assert.equal(R.occurrences(overridden,week,'hash','course')[0].slotId,'b');
  assert.equal(R.occurrences(closed,week,'hash','course').length,0);
});
test('independent resources can overlap, one resource has disjoint half-open time intervals',()=>{
  const a={slotId:'a',courseId:'course',scheduleId:'hash',startSecond:50,endSecond:100};
  const b={...a,slotId:'b',startSecond:100,endSecond:110};
  assert.doesNotThrow(()=>R.noCollisions([a,b]));
  assert.throws(()=>R.noCollisions([a,{...b,startSecond:99}]),/schedule_resource_conflict/);
});
test('bound large plans are rejected before unbounded Firestore resource scan',()=>{
  const many=plan([slot('a')],{days:Array.from({length:7},(_,day)=>({
    day,enabled:true,slots:Array.from({length:24},(_,i)=>slot(`slot_${day}_${i}`,
      {startSecond:i*3600,endSecond:i*3600+100,staffId:'staff_1',
        cohortId:'cohort_1',resourceId:'room_1'}))}))});
  assert.throws(()=>R.occurrences(many,week,'hash','course'),
    /schedule_resource_occurrence_limit/);
});
test('forged resource-day row cannot pass digital integrity check',()=>{
  const inst='inst',key=R.ledgerId(inst,'staff','staff_1','2026-11-23');
  const row={institutionId:inst,recordId:key,kind:'staff',resourceId:'staff_1',
    date:'2026-11-23',timezone:'Asia/Aden',bookings:[]};row.digest=R.digest(row);
  assert.equal(R.validateLedger(row,inst,key).bookings.length,0);
  row.bookings.push({scheduleId:'hash',courseId:'course',slotId:'one',
    startSecond:10,endSecond:20});
  assert.throws(()=>R.validateLedger(row,inst,key),/schedule_resource_integrity_failed/);
});
