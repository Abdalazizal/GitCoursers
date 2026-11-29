'use strict';
// Informational coverage only: points may contribute to multiple outcomes.
function outcomeCoverage(exam) {
  const declared = new Set(exam.outcomeIds || []);
  const counts = new Map([...declared].map(id => [id, {outcomeId:id, questionCount:0, points:0}]));
  let unlinkedQuestions = 0;
  for (const question of exam.questions || []) {
    const ids = new Set(question.outcomeIds || []);
    if (!ids.size) unlinkedQuestions++;
    for (const id of ids) {
      if (!counts.has(id)) counts.set(id,{outcomeId:id,questionCount:0,points:0});
      const row = counts.get(id); row.questionCount++; row.points += question.points;
    }
  }
  return {outcomes:[...counts.values()], uncoveredOutcomeIds:[...declared].filter(id => !counts.get(id).questionCount), undeclaredOutcomeIds:[...counts.keys()].filter(id => !declared.has(id)), unlinkedQuestions};
}
module.exports = {outcomeCoverage};
