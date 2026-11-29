'use strict';
// Server-side canonical metric data. Never trust values provided by a mobile
// UI; source collections are writable only with privileged Admin SDK.
const MAX_COUNT = 100000;
function boundedCount(value) {
  if (!Number.isSafeInteger(value) || value < 0 || value > MAX_COUNT) {
    throw new RangeError('Invalid metric count');
  }
  return value;
}
function buildMetrics({tasks, completed, courses, verifiedResults, averageScore}) {
  const tasksCount = boundedCount(tasks);
  const completedTasks = boundedCount(completed);
  const activeCourses = boundedCount(courses);
  const results = boundedCount(verifiedResults);
  if (completedTasks > tasksCount) throw new RangeError('completed exceeds tasks');
  if (results > 0 && !(Number.isFinite(averageScore) && averageScore >= 0 && averageScore <= 100)) {
    throw new RangeError('Invalid verified average');
  }
  // No evidence: client receives unavailable, not a fabricated zero.
  if (tasksCount === 0 && activeCourses === 0 && results === 0) return null;
  return {
    tasksCount, completedTasks, activeCourses,
    ...(results > 0 ? {averageScore: Math.round(averageScore * 100) / 100} : {}),
  };
}
module.exports = {buildMetrics, boundedCount};
