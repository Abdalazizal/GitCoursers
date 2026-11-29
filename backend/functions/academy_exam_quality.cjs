'use strict';
// Advisory only. Never sums outcome points, which can overlap.
function examQuality(exam) {
  const questions = Array.isArray(exam.questions) ? exam.questions : [];
  const declared = new Set(exam.outcomeIds || []);
  const covered = new Set();
  let linkedQuestions = 0, linkedPoints = 0, totalPoints = 0;
  const issues = [];
  const stems = new Map();
  questions.forEach((q,index) => {
    const stem = typeof q.stem === 'string' ? q.stem.normalize('NFC').trim().replace(/\s+/gu,' ').toLowerCase() : '';
    if (stem) {
      if (stems.has(stem)) issues.push({code:'duplicate_question_stem',questionIndex:index,firstQuestionIndex:stems.get(stem)});
      else stems.set(stem,index);
    }
    const points = Number.isFinite(q.points) && q.points >= 0 ? q.points : 0;
    totalPoints += points;
    const ids = new Set(q.outcomeIds || []);
    if ([...ids].some(id => declared.has(id))) { linkedQuestions++; linkedPoints += points; }
    for (const id of ids) if (declared.has(id)) covered.add(id);
    if (!ids.size) issues.push({code:'question_without_outcome',questionIndex:index});
    if ([...ids].some(id => !declared.has(id))) issues.push({code:'question_with_undeclared_outcome',questionIndex:index});
    if (!Number.isFinite(q.points) || q.points <= 0) issues.push({code:'question_without_positive_points',questionIndex:index});
  });
  for (const id of declared) if (!covered.has(id)) issues.push({code:'uncovered_outcome',outcomeId:id});
  const percent = (n,d) => d ? Math.round(n/d*10000)/100 : null;
  const issueCounts = {};
  for (const issue of issues) issueCounts[issue.code] = (issueCounts[issue.code] || 0) + 1;
  const affectedQuestionCount = new Set(issues.filter(i => Number.isInteger(i.questionIndex)).map(i => i.questionIndex)).size;
  return {issueCounts,issueCount:issues.length,affectedQuestionCount,advisory:true,questionCount:questions.length,declaredOutcomeCount:declared.size,coveredOutcomeCount:covered.size,linkedQuestions,linkedPoints,totalPoints,outcomeCoveragePercent:percent(covered.size,declared.size),questionAlignmentPercent:percent(linkedQuestions,questions.length),pointAlignmentPercent:percent(linkedPoints,totalPoints),issues};
}
module.exports={examQuality};
