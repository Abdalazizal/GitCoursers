'use strict';
const {gradePolicy} = require('./academy_examination_logic.cjs');

// An appeal can replace row.marks before the replacement grade is approved.
// Retain only the marks associated with the student's published revision.
function publishedMarks(row) {
  if (!row?.official) return null;
  const snapshot = row.publishedMarks;
  if (snapshot) {
    if (snapshot.revision !== row.official.revision || !snapshot.marks) {
      throw new Error('exam_feedback_revision_mismatch');
    }
    return snapshot;
  }
  // Older attempts have no frozen item breakdown. The currently approved
  // row is audited and can be upgraded before its first new appeal write.
  return row.status === 'approved' && row.officialRevision === row.official.revision && row.marks
    ? {revision: row.official.revision, marks: row.marks} : null;
}

function studentFeedback(exam, row, at) {
  if (!row?.official || Date.parse(at) < Date.parse(exam.endAt)) return null;
  const snapshot = publishedMarks(row);
  if (!snapshot) return null;
  const grade = gradePolicy(exam, snapshot.marks);
  const official = row.official;
  if (grade.earned !== official.earned || grade.maxPoints !== official.maxPoints ||
      grade.percent !== official.percent || grade.passed !== official.passed) {
    throw new Error('exam_feedback_result_mismatch');
  }
  const outcomes = new Map();
  const items = exam.questions.map(question => {
    const earned = snapshot.marks[question.id];
    for (const id of question.outcomeIds) {
      const outcome = outcomes.get(id) ?? {id, earned: 0, possible: 0, questions: 0};
      outcome.earned += earned;
      outcome.possible += question.points;
      outcome.questions++;
      outcomes.set(id, outcome);
    }
    return {id: question.id, earned, possible: question.points};
  });
  return {officialRevision: snapshot.revision, items, outcomes: [...outcomes.values()]};
}

module.exports = {studentFeedback, publishedMarks};
