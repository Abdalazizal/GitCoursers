'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const P=require('../functions/academy_calendar_push_logic.cjs');
const sub={institutionId:'inst',ownerUid:'uid',courseId:'course',weekId:'week',status:'active'};
const slot={id:'slot',startSecond:36000,endSecond:39600,visible:true,
  title:'درس',reminderBeforeSeconds:900};
const plan={mode:'published',timezone:'Asia/Aden',days:Array.from({length:7},(_,day)=>({day,enabled:true,slots:day===0?[slot]:[]})),exceptions:[]};
const week={mode:'published',startOn:'2026-11-23',endOn:'2026-11-30'};
test('reminder due time calculated precisely from event UTC minus seconds',()=>{
  const jobs=P.buildJobs(sub,plan,week,'course','week',1,new Date('2026-11-23T06:00:00Z'),10);
  assert.equal(jobs.length,1);assert.equal(jobs[0].dueAt.toISOString(),'2026-11-23T06:45:00.000Z');
  assert.equal(jobs[0].title,'تذكير بموعد أكاديمي');
});
test('job id stable but version-isolated prevents stale schedule duplicate',()=>{
  const a=P.jobId('i','u','c','w','slot',1),b=P.jobId('i','u','c','w','slot',2);
  assert.notEqual(a,b);assert.equal(a,P.jobId('i','u','c','w','slot',1));
});
test('disabled subscription or hidden plan generates no jobs',()=>{
  assert.equal(P.buildJobs({...sub,status:'disabled'},plan,week,'course','week',1,new Date('2026-11-23T06:00:00Z')).length,0);
  assert.equal(P.buildJobs(sub,{...plan,mode:'hidden'},week,'course','week',1,new Date('2026-11-23T06:00:00Z')).length,0);
});
test('lease and delivery require current approved revision and fresh due time',()=>{
  const job={status:'queued',attempts:0,dueAt:new Date('2026-11-23T06:45:00Z')};
  assert.equal(P.leaseReady(job,new Date('2026-11-23T06:45:00Z')),true);
  assert.equal(P.shouldDeliver({...job,status:'sending',sourceRevision:1},sub,plan,2,new Date('2026-11-23T06:46:00Z')),false);
  assert.equal(P.shouldDeliver({...job,status:'sending',sourceRevision:1},sub,plan,1,new Date('2026-11-23T07:30:00Z')),false);
  assert.equal(P.shouldDeliver({...job,status:'sending',sourceRevision:1},sub,plan,1,new Date('2026-11-23T06:46:00Z')),true);
});
