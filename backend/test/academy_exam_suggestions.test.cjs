'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {runExamDesk} = require('../functions/academy_exam_lifecycle.cjs');
const {saveExam, decideExam} = require('../functions/academy_exam_studio.cjs');
const {accessKey} = require('../functions/academy_department_enterprise_transaction.cjs');
const {digestState} = require('../functions/academy_department_enterprise_logic.cjs');
const {setup, people, institutionId, departmentId, examId: legacyId, root} = require('./fixtures/exam_workflow.cjs');

const {teacher, reviewer, coordinator, rechecker, appealReviewer, student, classmate} = people;
const examId = 'mixed_paper';
const rationale = 'Please review the explanation and the recorded awards.';
const keyedAnswers = {choice: 'six', truth: 'false', essay: 'I used division.'};
const manualMarks = {choice: 2, truth: 1, essay: 3};
const params = (f, auth, input) => ({db: f.db, auth, getUser: f.getUser, now: f.now,
  serverTimestamp: f.now, input: {institutionId, expectedActorUid: auth.uid, ...input}});
const act = (f, who, id, action, fields = {}) =>
  runExamDesk(params(f, who, {examId: id, action, ...fields}));
const suggest = (f, uid = student.uid, revision = 2, actor = teacher, id = examId) =>
  act(f, actor, id, 'suggest', {studentUid: uid, expectedRevision: revision});
const marks = (f, actor, revision) => act(f, actor, examId, 'mark', {
  rows: [{studentUid: student.uid, expectedRevision: revision, marks: manualMarks}],
});

async function keyedFixture() {
  const f = await setup();
  const decide = (who, action, id, revision, more = {}) => decideExam(params(f, who,
    {departmentId, action, examId: id, expectedRevision: revision, ...more}));
  await decide(reviewer, 'cancel', legacyId, 3, {reason: 'Replace this paper before opening the sitting.'});
  await saveExam(params(f, teacher, {examId, departmentId, cohortId: 'cohort_1', courseId: 'track_1',
    title: 'Mixed assessment', resourceId: 'room_1', startAt: '2026-11-17T06:10:00Z',
    endAt: '2026-11-17T07:00:00Z', proctorUids: [teacher.uid], examKind: 'quiz', passPoints: 5,
    outcomeIds: ['arithmetic'], expectedRevision: 0, answerKeys: {choice: 'six', truth: 'false'},
    questions: [
      {id: 'choice', kind: 'multiple_choice', stem: '12/2', points: 4,
        options: ['six', 'eight'], outcomeIds: ['arithmetic']},
      {id: 'truth', kind: 'true_false', stem: '12/2 equals eight.', points: 2,
        outcomeIds: ['arithmetic']},
      {id: 'essay', kind: 'essay', stem: 'Explain how you checked the result.', points: 4,
        rubric: 'Describe the calculation.', outcomeIds: ['arithmetic']},
    ]}));
  await decide(teacher, 'submit', examId, 1);
  await decide(reviewer, 'approve', examId, 2);
  return f;
}
async function submit(f, answers, who = student, id = examId) {
  await act(f, who, id, 'start');
  await act(f, who, id, 'submit', {expectedRevision: 1, answers});
}
async function unchanged(f, operation) {
  const original = structuredClone(f.db.rows);
  try { return await operation(); }
  finally { assert.deepEqual(f.db.rows, original, 'Suggestion must be strictly read-only'); }
}

test('correct objective responses earn full suggestions; essays stay manual and staff may override', async () => {
  const f = await keyedFixture();
  await submit(f, keyedAnswers);
  const result = await unchanged(f, () => suggest(f));
  assert.deepEqual(result, {examId, studentUid: student.uid, revision: 2, available: true,
    suggestedMarks: {choice: 4, truth: 2}, manualQuestionIds: ['essay']});
  assert.deepEqual(f.byCollection('academy_official_results'), []);
  await assert.rejects(act(f, reviewer, examId, 'approve', {studentUid: student.uid, expectedRevision: 2}),
    /persisted_marks_required/);
  await marks(f, teacher, 2); // Explicit partial credit overrides both suggestions.
  assert.equal(f.byCollection('academy_official_results')[0].current, null);
  await assert.rejects(suggest(f, student.uid, 3), /submitted_answers_required/);
  await act(f, reviewer, examId, 'approve', {studentUid: student.uid, expectedRevision: 3});
  assert.equal(f.byCollection('academy_official_results')[0].current.percent, 60);
});

test('wrong or omitted objective answers each earn zero; written answers never imply automatic credit', async () => {
  const f = await keyedFixture();
  await submit(f, {choice: 'eight', truth: 'true', essay: 'six'});
  await submit(f, {essay: 'there are no objective responses'}, classmate);
  for (const who of [student, classmate]) {
    const row = await unchanged(f, () => suggest(f, who.uid));
    assert.deepEqual(row.suggestedMarks, {choice: 0, truth: 0});
    assert.deepEqual(row.manualQuestionIds, ['essay']);
  }
});

test('historical exam without a validated key returns every question for manual marking', async () => {
  const f = await setup();
  await submit(f, {q1: 'four', q2: 'An explanation'}, student, legacyId);
  const response = await unchanged(f, () => suggest(f, student.uid, 2, teacher, legacyId));
  assert.deepEqual(response, {examId: legacyId, studentUid: student.uid, revision: 2, available: false,
    suggestedMarks: {}, manualQuestionIds: ['q1', 'q2']});
});

test('suggestions require the current teacher identity, an edit grant, and a verified student', async () => {
  const f = await keyedFixture();
  await submit(f, keyedAnswers);
  for (const who of [student, classmate]) {
    await assert.rejects(unchanged(f, () => suggest(f, student.uid, 2, who)), /permission_denied/);
  }
  await assert.rejects(unchanged(f, () => act(f, teacher, examId, 'suggest',
    {studentUid: student.uid, expectedRevision: 2, expectedActorUid: rechecker.uid})), /permission_denied/);
  const grantPath = root + '/academy_department_access/' + accessKey(departmentId, teacher.uid);
  const grant = f.db.rows.get(grantPath);
  f.db.put(grantPath, {...grant, rights: ['view']});
  await assert.rejects(unchanged(f, () => suggest(f)), /permission_denied/);
  f.db.put(grantPath, grant);
  f.identities.get(teacher.uid).disabled = true;
  await assert.rejects(unchanged(f, () => suggest(f)), /permission_denied/);
  f.identities.get(teacher.uid).disabled = false;
  f.identities.get(student.uid).disabled = true;
  await assert.rejects(unchanged(f, () => suggest(f)), /unverified_student/);
});

test('suggestions require a current sealed submission and refuse altered answers and stale revisions', async () => {
  const f = await keyedFixture();
  await act(f, student, examId, 'start');
  await assert.rejects(unchanged(f, () => suggest(f, student.uid, 1)), /submitted_answers_required/);
  await act(f, student, examId, 'submit', {expectedRevision: 1, answers: keyedAnswers});
  await assert.rejects(unchanged(f, () => suggest(f, student.uid, 1)), /revision_conflict/);
  const [path, prior] = [...f.db.rows.entries()].find(([k]) => k.includes('/academy_exam_attempts/'));
  const tampered = {...prior, answers: {...prior.answers, choice: 'eight'}};
  f.db.put(path, tampered);
  await assert.rejects(unchanged(f, () => suggest(f)), /attempt_integrity_failed/);
  const auditPath = path.replace('/academy_exam_attempts/', '/academy_exam_attempt_audit/') + '_r2';
  f.db.put(auditPath, {...f.db.rows.get(auditPath), digest: digestState(tampered)});
  await assert.rejects(unchanged(f, () => suggest(f)), /submitted_answers_required/);
});

test('suggestions re-read approved attendance and registration at scoring time', async () => {
  const f = await keyedFixture();
  await submit(f, keyedAnswers);
  const sheetPath = root + '/academy_department_attendance/' + f.attendanceId;
  const sheet = f.db.rows.get(sheetPath);
  f.db.rows.delete(sheetPath);
  await assert.rejects(unchanged(f, () => suggest(f)), /approved_exam_attendance_required/);
  f.db.put(sheetPath, sheet);
  await f.departmentRecord('enroll_1', 'enrollment', null, 'retire', 3);
  await assert.rejects(unchanged(f, () => suggest(f)), /active_course_enrollment_required/);
});

test('only independent recheckers can request suggestions on a reopened paper', async () => {
  const f = await keyedFixture();
  await submit(f, keyedAnswers);
  await marks(f, coordinator, 2);
  await act(f, reviewer, examId, 'approve', {studentUid: student.uid, expectedRevision: 3});
  await act(f, student, examId, 'appeal', {reason: rationale, expectedRevision: 4});
  await act(f, appealReviewer, examId, 'acceptAppeal',
    {reason: rationale, studentUid: student.uid, expectedRevision: 5});
  for (const who of [coordinator, reviewer]) {
    await assert.rejects(unchanged(f, () => suggest(f, student.uid, 6, who)), /separation_of_duties/);
  }
  const response = await unchanged(f, () => suggest(f, student.uid, 6, rechecker));
  assert.deepEqual(response.suggestedMarks, {choice: 4, truth: 2});
  assert.equal(f.byCollection('academy_official_results')[0].current.percent, 60);
});
