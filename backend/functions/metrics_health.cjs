'use strict';
/** Independent verification for server-published learning metrics.
 * A client-supplied count is never accepted as evidence. Status is observable
 * without exposing any student's underlying academic records in logs.
 */
const {buildMetrics} = require('./metrics_logic.cjs');
const FIELDS = ['tasksCount','completedTasks','activeCourses','averageScore'];
const MAX_AGE_MS = 48 * 60 * 60 * 1000;
function timestampMillis(value) {
  if (value && typeof value.toMillis === 'function') return value.toMillis();
  if (Number.isSafeInteger(value) && value > 0) return value;
  return null;
}
function assessMetricsHealth({sources, published, nowMs, expectedUid, maxAgeMs = MAX_AGE_MS}) {
  if (!Number.isSafeInteger(nowMs) || nowMs <= 0 || !Number.isSafeInteger(maxAgeMs) ||
      maxAgeMs <= 0 || maxAgeMs > 7 * 24 * 60 * 60 * 1000) {
    throw new RangeError('Invalid metric audit clock or retention window');
  }
  const expected = buildMetrics(sources);
  if (expected === null) return {
    status: published == null ? 'unavailable' : 'unexpected-published',
    fields: [], expected:null,
  };
  if (!published || typeof published !== 'object') {
    return {status:'missing',fields:[],expected};
  }
  const different = FIELDS.filter(field => {
    if (!Object.hasOwn(expected,field) && !Object.hasOwn(published,field)) return false;
    return !Object.hasOwn(expected,field) || published[field] !== expected[field];
  });
  if (published.schemaVersion !== 1 || !published.ownerUid ||
      typeof published.ownerUid !== 'string') different.push('schema');
  if (expectedUid !== undefined && published.ownerUid !== expectedUid)
    different.push('ownerUid');
  if (different.length) return {status:'mismatch',fields:different,expected};
  const updated = timestampMillis(published.updatedAt);
  if (updated === null || updated > nowMs + 5*60*1000 || nowMs - updated > maxAgeMs) {
    return {status:'stale',fields:['updatedAt'],expected};
  }
  return {status:'fresh',fields:[],expected};
}
module.exports={assessMetricsHealth,timestampMillis,MAX_AGE_MS};
