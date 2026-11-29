'use strict';
/** Deterministic local CPU microbenchmark; NOT Firebase quota/network load test. */
const {performance}=require('node:perf_hooks');
const CAL=require('../functions/academy_calendar_sync_logic.cjs');
const PUSH=require('../functions/academy_calendar_push_logic.cjs');
const days=Array.from({length:7},(_,day)=>({day,enabled:true,slots:Array.from({length:20},(_,i)=>({
  id:`activity_${day}_${i}`,visible:true,startSecond:i*3600,endSecond:i*3600+1700,
  title:`محاضرة ${i}`,description:'',location:'',reminderBeforeSeconds:300}))}));
const schedule={mode:'published',timezone:'Asia/Aden',days,exceptions:[]};
const week={mode:'published',startOn:'2026-11-23',endOn:'2026-11-30'};
const subscription={institutionId:'academy_inst',ownerUid:'teacher_uid',status:'active'};
const runs=30;const start=performance.now();
let events=0,jobs=0;
for(let k=0;k<runs;k++){
  const rows=CAL.occurrences(schedule,week,'course_1','week_1');events+=rows.length;
  jobs+=PUSH.buildJobs(subscription,schedule,week,'course_1','week_1',1,
    new Date('2026-11-22T00:00:00Z'),72).length;
}
const milliseconds=Math.round(performance.now()-start);
process.stdout.write(JSON.stringify({kind:'local_cpu_only',runs,events,
  jobs,milliseconds,eventsPerSecond:Math.round(events*1000/Math.max(1,milliseconds)),
  firestoreEmulatorUsed:false,realApiUsed:false})+'\n');
