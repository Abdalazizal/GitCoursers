'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {assessMetricsHealth,timestampMillis}=require('../functions/metrics_health.cjs');
const now=1763500000000;
const sources={tasks:8,completed:5,courses:2,verifiedResults:2,averageScore:89.5};
const published={tasksCount:8,completedTasks:5,activeCourses:2,
  averageScore:89.5,ownerUid:'student01',schemaVersion:1,updatedAt:now-1000};
test('healthy aggregate preserves verified data',()=>{
  const result=assessMetricsHealth({sources,published,nowMs:now});
  assert.equal(result.status,'fresh');
  assert.deepEqual(result.fields,[]);
});
test('detect changed totals without emitting private values as defects',()=>{
  const r=assessMetricsHealth({sources,published:{...published,tasksCount:9},nowMs:now});
  assert.equal(r.status,'mismatch');assert.deepEqual(r.fields,['tasksCount']);
});
test('staleness and clock skew are explicit',()=>{
  assert.equal(assessMetricsHealth({sources,published:{...published,
    updatedAt:now-49*60*60*1000},nowMs:now}).status,'stale');
  assert.equal(assessMetricsHealth({sources,published:{...published,
    updatedAt:now+6*60*1000},nowMs:now}).status,'stale');
});
test('no evidence never publishes fabricated zero',()=>{
  const empty={tasks:0,completed:0,courses:0,verifiedResults:0,averageScore:null};
  assert.equal(assessMetricsHealth({sources:empty,published:null,nowMs:now}).status,
    'unavailable');
  assert.equal(assessMetricsHealth({sources:empty,published,nowMs:now}).status,
    'unexpected-published');
});
test('missing published document is observable',()=>{
  assert.equal(assessMetricsHealth({sources,published:null,nowMs:now}).status,'missing');
});
test('unverifiable clock and invalid aggregates fail closed',()=>{
  assert.throws(()=>assessMetricsHealth({sources,published,nowMs:-1}));
  assert.throws(()=>assessMetricsHealth({sources:{...sources,completed:9},published,nowMs:now}));
});
test('Firestore timestamps can be read without Firebase library',()=>{
  assert.equal(timestampMillis({toMillis:()=>now}),now);
  assert.equal(timestampMillis({}),null);
});

test('metrics from a different student are marked mismatched',()=>{
  const result=assessMetricsHealth({sources,published,nowMs:now,expectedUid:'anotherStudent'});
  assert.equal(result.status,'mismatch');
  assert.deepEqual(result.fields,['ownerUid']);
});
