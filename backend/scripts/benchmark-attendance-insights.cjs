'use strict';
/** CPU-only benchmark; never presented as Firestore or real device throughput. */
const {performance}=require('node:perf_hooks');
const L=require('../functions/academy_attendance_insights_logic.cjs');
const pages=100,perPage=50;
const rows=Array.from({length:pages*perPage},(_,i)=>({
  recordId:`attendance_${i}`,institutionId:'school_01',departmentId:'dept_1',
  date:`2026-11-${String(1+i%28).padStart(2,'0')}`,sessionId:`session_${i%15}`,
  workflowStatus:'approved',revision:3,current:{active:true,
    occurrence:{cohortId:`cohort_${i%5}`},
    entries:Array.from({length:50},(_,j)=>({studentUid:`student_${j}`,
      status:j%9===0?'absent':j%11===0?'late':'present'}))}}));
const begin=performance.now();let observed=0;
for(let i=0;i<rows.length;i+=perPage){const subset=rows.slice(i,i+perPage);
  const result=L.calc(subset);
  observed+=result.approvedSheetsCounted;
}
const milliseconds=Math.ceil(performance.now()-begin);
if(observed!==pages*perPage)throw Error('benchmark_record_mismatch');
const report={type:'local_cpu_only',pages,rows:observed,studentEntries:observed*50,
  milliseconds,firestoreRead:false,emulatorRun:false,liveDeviceRun:false};
process.stdout.write(JSON.stringify(report)+'\n');
