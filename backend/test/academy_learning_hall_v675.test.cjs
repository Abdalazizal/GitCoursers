'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {validate,runCohortAnalytics}=require('../functions/academy_learning_hall_cohort_analytics_transaction.cjs');
const sha='a'.repeat(64);
const input={institutionId:'school',cohortId:'cohort',lessonId:'lesson',assetSha256:sha};
test('strict request and hash validation',()=>{
 assert.deepEqual(validate(input),input);
 for(const invalid of [{...input,assetSha256:'invalid'},{...input,studentUid:'someone'},{...input,cohortId:'../'}])
  assert.throws(()=>validate(invalid));
});
test('rejects student analytics access before database reads',async()=>{
 const db={collection(){throw Error('database_accessed')}};
 await assert.rejects(runCohortAnalytics({db,auth:{uid:'student'},input}),
  error=>error.message!=='database_accessed');
});
