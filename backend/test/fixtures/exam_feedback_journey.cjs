'use strict';
const assert = require('node:assert/strict');
const {departmentId, examId: previousExamId} = require('./exam_workflow.cjs');
const {saveExam, decideExam, runExamStudio} = require('../../functions/academy_exam_studio.cjs');
const {runExamDesk} = require('../../functions/academy_exam_lifecycle.cjs');

async function feedbackJourney(f, serverTimestamp = f.now) {
  const {student, teacher, reviewer, rechecker, appealReviewer, finalReviewer, classmate} = f.people;
  const institutionId = teacher.token.institutionId;
  const examId = 'reasoning_quiz';
  const target = {studentUid: student.uid};
  const reason = 'أطلب مراجعة معيار التعليل والدرجة المرصودة للسؤال الثالث.';
  const call = (fn, auth, fields) => fn({db: f.db, auth, now: f.now, getUser: f.getUser, serverTimestamp,
    input: {institutionId, examId, expectedActorUid: auth.uid, ...fields}});
  const studio = (fn, who, fields) => call(fn, who, {departmentId, ...fields});
  const desk = (who, action, fields = {}) => call(runExamDesk, who, {action, ...fields});
  const own = async () => (await desk(student, 'view')).attempt;
  const mark = (who, expectedRevision, explanation) => desk(who, 'mark', {rows: [
    {...target, expectedRevision, marks: {choice: 3, truth: 0, explanation}},
  ]});
  const key = {choice: 'أربعة', truth: 'false'};
  await studio(decideExam, reviewer, {examId: previousExamId, expectedRevision: 3, action: 'cancel',
    reason: 'استبدال الموعد التجريبي قبل فتح المحاولات'});
  await studio(saveExam, teacher, {title: 'مسائل وتعليل', examKind: 'quiz', cohortId: 'cohort_1',
    courseId: 'track_1', resourceId: 'room_1', proctorUids: [teacher.uid], expectedRevision: 0,
    startAt: '2026-11-17T06:00:00Z', endAt: '2026-11-17T07:00:00Z', passPoints: 6,
    outcomeIds: ['arithmetic', 'reasoning'], answerKeys: key, questions: [
      {kind: 'multiple_choice', id: 'choice', stem: 'ما مجموع اثنين واثنين؟', options: ['ثلاثة','أربعة'],
        points: 3, outcomeIds: ['arithmetic','reasoning']},
      {kind: 'true_false', id: 'truth', stem: 'مجموع العددين فردي.', points: 2, outcomeIds: ['arithmetic']},
      {kind: 'essay', id: 'explanation', stem: 'اشرح كيف تحققت من إجابتك.',
        points: 5, outcomeIds: ['reasoning'], rubric: 'صحة خطوات الجمع والتحقق.'},
    ]});
  await studio(decideExam, teacher, {expectedRevision: 1, action: 'submit'});
  const reviewed = await studio(runExamStudio, reviewer, {expectedRevision: 2, action: 'key'});
  assert.deepEqual(reviewed.answerKeys, key);
  await studio(decideExam, reviewer, {expectedRevision: 2, action: 'approve'});
  await desk(student, 'start');
  await desk(student, 'submit', {expectedRevision: 1, answers: {
    choice: 'أربعة', truth: 'true', explanation: 'تحققت من مجموعتين متساويتين.'}});
  const suggestion = await desk(teacher, 'suggest', {...target, expectedRevision: 2});
  assert.deepEqual(suggestion.suggestedMarks, {choice: 3, truth: 0});
  assert.deepEqual(suggestion.manualQuestionIds, ['explanation']);
  assert.equal((await own()).official, null);
  await mark(teacher, 2, 3);
  assert.equal((await own()).official, null);
  await desk(reviewer, 'approve', {...target, expectedRevision: 3});
  assert.equal((await own()).official.percent, 60);
  assert.equal((await own()).feedback, undefined);
  f.state.time = '2026-11-17T07:00:00.000Z';
  const first = (await own()).feedback;
  assert.deepEqual(first.outcomes, [
    {id: 'arithmetic', earned: 3, possible: 5, questions: 2},
    {id: 'reasoning', earned: 6, possible: 8, questions: 2},
  ]);
  await assert.rejects(desk(classmate, 'view', target), /permission_denied/);
  await desk(student, 'appeal', {reason, expectedRevision: 4});
  await desk(appealReviewer, 'acceptAppeal', {...target, reason, expectedRevision: 5});
  await mark(rechecker, 6, 5);
  const pending = await own();
  assert.equal(pending.official.percent, 60);
  assert.deepEqual(pending.feedback, first);
  await desk(finalReviewer, 'approve', {...target, expectedRevision: 7});
  const final = await own();
  assert.equal(final.official.percent, 80);
  assert.equal(final.feedback.officialRevision, final.official.revision);
  assert.deepEqual(final.feedback.outcomes.map(o => o.earned), [3, 8]);
  assert.deepEqual(final.feedback.items.map(i => i.earned), [3, 0, 5]);
  assert.ok(final.feedback.officialRevision > first.officialRevision);
  return {examId, suggested: suggestion.suggestedMarks, manual: suggestion.manualQuestionIds,
    beforeApproval: null, beforeClosing: {publishedPercent: 60, itemBreakdownVisible: false},
    approvedBreakdown: first, pendingAppealPercent: pending.official.percent,
    updatedPercent: final.official.percent, updatedBreakdown: final.feedback};
}
module.exports = {feedbackJourney};
