'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {buildMetrics, boundedCount} = require('../functions/metrics_logic.cjs');
test('unverified/absent source is unavailable, not zero', () => {
  assert.equal(buildMetrics({tasks:0,completed:0,courses:0,verifiedResults:0,averageScore:null}), null);
});
test('valid canonical metrics include only evidenced scores', () => {
  assert.deepEqual(buildMetrics({tasks:12, completed:8, courses:3,
    verifiedResults:2, averageScore:82.125}),
    {tasksCount:12,completedTasks:8,activeCourses:3,averageScore:82.13});
  assert.deepEqual(buildMetrics({tasks:2,completed:0,courses:0,
    verifiedResults:0,averageScore:null}),
    {tasksCount:2,completedTasks:0,activeCourses:0});
});
test('reject negative, excessive and inconsistent aggregate values', () => {
  for (const bad of [-1, NaN, Infinity, 1.3, 100001, '4']) {
    assert.throws(() => boundedCount(bad), RangeError);
  }
  assert.throws(() => buildMetrics({tasks:1,completed:2,courses:0,
    verifiedResults:0,averageScore:null}), RangeError);
  assert.throws(() => buildMetrics({tasks:2,completed:1,courses:0,
    verifiedResults:1,averageScore:122}), RangeError);
});
