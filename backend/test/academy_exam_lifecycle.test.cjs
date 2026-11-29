'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {runExamDesk} = require('../functions/academy_exam_lifecycle.cjs');
const {assertApprovedProvenance, assertAuditChain, projectApproved} =
  require('../functions/academy_internal_results_logic.cjs');
const {setup, people, institutionId, examId, root} = require('./fixtures/exam_workflow.cjs');

const {student, classmate, outsider, teacher, coordinator, reviewer, rechecker, appealReviewer, finalReviewer} = people;
const complete = {q1: 'four', q2: 'Two equal groups of two.'};
const originalMarks = {q1: 4, q2: 1};
const newMarks = {q1: 4, q2: 4};
const reason = 'Please check the awarded points for the explanation.';
const officialRecords = f => f.byCollection('academy_official_results');
const act = (f, auth, action, fields = {}) => runExamDesk({
  db: f.db, now: f.now, getUser: f.getUser, auth, input: {institutionId, examId, action, ...fields},
});
const view = async (f, auth, studentUid) => (await act(f, auth, 'view', studentUid ? {studentUid} : {})).attempt;
const start = (f, auth) => act(f, auth, 'start', {attendanceId: f.attendanceId});
const submit = (f, auth, expectedRevision = 1) => act(f, auth, 'submit', {expectedRevision, answers: complete});
const markRow = (u, expectedRevision, marks = originalMarks) => ({studentUid: u.uid, expectedRevision, marks});
const mark = (f, auth, ...rows) => act(f, auth, 'mark', {rows});
const decision = (f, actor, action, u, expectedRevision) => act(f, actor, action, {
  studentUid: u.uid, expectedRevision, ...(action === 'approve' ? {} : {reason}),
});

async function submitted(f, who = student) {
  await start(f, who);
  await submit(f, who);
}

async function approved(f, marker = teacher) {
  await submitted(f);
  await mark(f, marker, markRow(student, 2));
  await decision(f, reviewer, 'approve', student, 3);
}

async function failsAtomically(f, operation, error) {
  const snapshot = structuredClone(f.db.rows);
  await assert.rejects(operation, error);
  assert.deepEqual(f.db.rows, snapshot, 'Failed command must leave domain records and audit events untouched');
}

test('student resumes saved answers, submits once, and sees only the independently approved grade', async () => {
  const f = await setup();
  const before = await act(f, student, 'view');
  assert.equal(before.attempt, null);
  assert.ok(!before.exam.questions?.length);
  await start(f, student);
  assert.equal((await view(f, student)).status, 'in_progress');
  await act(f, student, 'saveAnswers', {expectedRevision: 1, answers: {q1: 'four'}});
  assert.deepEqual((await view(f, student)).answers, {q1: 'four'});
  await submit(f, student, 2);
  const sealed = await view(f, teacher, student.uid);
  assert.deepEqual(sealed.answers, complete);
  assert.equal(sealed.status, 'submitted');
  await failsAtomically(f, () => act(f, student, 'saveAnswers', {expectedRevision: 3, answers: {q1: 'five'}}),
    /locked|submitted|transition|in_progress|state/);
  await failsAtomically(f, () => decision(f, reviewer, 'approve', student, 3),
    /transition|marked|mark|review|state/);
  await mark(f, teacher, markRow(student, 3));
  const pending = await view(f, student);
  assert.ok(!pending.official);
  assert.ok(!pending.marks);
  assert.equal(officialRecords(f).length, 1);
  assert.equal(officialRecords(f)[0].current, null);
  assert.equal(officialRecords(f)[0].workflowStatus, 'submitted');
  await decision(f, reviewer, 'approve', student, 4);
  const published = await view(f, student);
  assert.equal(published.status, 'approved');
  assert.equal(published.official.percent, 50);
  assert.equal(published.official.passed, false);
  const [record] = officialRecords(f);
  assert.equal(record.current.approvedBy, reviewer.uid);
  assert.equal(record.lastEditorUid, teacher.uid);
  assert.equal(record.current.courseVerification.enrollmentRecordId, 'enroll_1');
  assert.equal(projectApproved(record).percent, 50);
  const events = f.byCollection('academy_official_audit');
  assert.equal(assertAuditChain(record, events).length, 3);
  assertApprovedProvenance({institutionId, recordId: record.recordId, row: record,
    audit: events.find(e => e.revision === record.current.approvalRevision)});
});

test('appeal reviews and regrading preserve the published grade and original answers until a new approval', async () => {
  const f = await setup();
  await approved(f, coordinator);
  await act(f, student, 'appeal', {expectedRevision: 4, reason});
  assert.equal((await view(f, student)).appeal.status, 'submitted');
  for (const actor of [coordinator, reviewer]) await failsAtomically(f,
    () => decision(f, actor, 'acceptAppeal', student, 5), /separation|independent|permission/);
  await decision(f, appealReviewer, 'acceptAppeal', student, 5);
  for (const marker of [coordinator, reviewer]) await failsAtomically(f,
    () => mark(f, marker, markRow(student, 6, newMarks)), /separation|independent|permission/);
  await mark(f, rechecker, markRow(student, 6, newMarks));
  assert.equal((await view(f, student)).official.percent, 50);
  assert.equal(officialRecords(f)[0].current.percent, 50);
  await failsAtomically(f, () => decision(f, coordinator, 'approve', student, 7),
    /separation|independent|permission/);
  await decision(f, finalReviewer, 'approve', student, 7);
  const corrected = await view(f, student);
  assert.equal(corrected.official.percent, 80);
  assert.equal(corrected.official.passed, true);
  assert.equal(corrected.appeal.status, 'rechecked');
  assert.deepEqual((await view(f, rechecker, student.uid)).answers, complete);
  const [current] = officialRecords(f);
  const events = assertAuditChain(current, f.byCollection('academy_official_audit'));
  assert.deepEqual(events.filter(e => e.action === 'approve').map(e => e.approvedSnapshot.percent), [50, 80]);
});

test('a rejected appeal retains the published grade and cannot be reconsidered with a stale revision', async () => {
  const f = await setup();
  await approved(f);
  await act(f, student, 'appeal', {expectedRevision: 4, reason});
  await decision(f, appealReviewer, 'rejectAppeal', student, 5);
  const attempt = await view(f, student);
  assert.equal(attempt.appeal.status, 'rejected');
  assert.equal(attempt.official.percent, 50);
  await failsAtomically(f, () => decision(f, finalReviewer, 'acceptAppeal', student, 5),
    /revision|transition|appeal/);
});

test('editing and approval both require current registration and separately approved attendance', async () => {
  const f = await setup({attendance: ['present', 'absent']});
  await failsAtomically(f, () => start(f, outsider), /exam_presence_required/);
  await failsAtomically(f, () => start(f, classmate), /exam_presence_required/);
  await submitted(f);
  await mark(f, teacher, markRow(student, 2));
  await f.departmentRecord('enroll_1', 'enrollment', null, 'retire', 3);
  await failsAtomically(f, () => decision(f, reviewer, 'approve', student, 3),
    /enrollment|enrolled|eligible|membership/);
  assert.equal(officialRecords(f)[0].current, null);
});

test('a score preview, a foreign attendance sheet, and an unsubmitted attempt cannot become official', async () => {
  const f = await setup();
  await failsAtomically(f, () => act(f, student, 'start', {attendanceId: 'att_other'}),
    /attendance|sheet|occurrence/);
  await start(f, student);
  await failsAtomically(f, () => mark(f, teacher, markRow(student, 1)),
    /transition|submitted|state/);
  await failsAtomically(f, () => act(f, reviewer, 'approve', {studentUid: student.uid,
    expectedRevision: 1, percent: 100, official: true}), /invalid|argument|unexpected|keys/);
  assert.deepEqual(officialRecords(f), []);
});

test('a mark batch commits all candidate drafts together and rolls back both if one mark is invalid', async () => {
  const f = await setup();
  await submitted(f, student);
  await submitted(f, classmate);
  await failsAtomically(f, () => mark(f, teacher, markRow(student, 2),
    markRow(classmate, 2, {q1: 4, q2: 7})), /invalid_mark/);
  assert.equal(officialRecords(f).length, 0);
  await mark(f, teacher, markRow(student, 2), markRow(classmate, 2, newMarks));
  assert.equal(officialRecords(f).length, 2);
  assert.ok(officialRecords(f).every(r => r.current === null && r.workflowStatus === 'submitted'));
  assert.equal((await view(f, teacher, classmate.uid)).status, 'marked');
  await failsAtomically(f, () => mark(f, teacher, markRow(student, 2)), /revision|transition/);
});

test('authorized staff cannot approve their own marks and independent rejection returns the paper for marking', async () => {
  const f = await setup();
  await submitted(f);
  await mark(f, coordinator, markRow(student, 2));
  await failsAtomically(f, () => decision(f, coordinator, 'approve', student, 3),
    /separation|independent|permission/);
  await decision(f, reviewer, 'reject', student, 3);
  assert.equal((await view(f, teacher, student.uid)).status, 'submitted');
  assert.equal(officialRecords(f)[0].current, null);
  await mark(f, teacher, markRow(student, 4, newMarks));
  await decision(f, reviewer, 'approve', student, 5);
  assert.equal((await view(f, student)).official.percent, 80);
});

test('server time bounds attempts and stale concurrent requests cannot replace a sealed response', async () => {
  const f = await setup();
  f.state.time = '2026-11-17T05:59:59.999Z';
  await failsAtomically(f, () => start(f, student), /window|time|early|open|started/);
  f.state.time = '2026-11-17T06:00:00.000Z';
  await start(f, student);
  const sameRevision = await Promise.allSettled([
    act(f, student, 'saveAnswers', {expectedRevision: 1, answers: {q1: 'four'}}),
    act(f, student, 'saveAnswers', {expectedRevision: 1, answers: {q1: 'five'}}),
  ]);
  assert.deepEqual(sameRevision.map(r => r.status).sort(), ['fulfilled', 'rejected']);
  assert.match(sameRevision.find(r => r.status === 'rejected').reason.message, /revision/);
  f.state.time = '2026-11-17T07:00:00.000Z';
  await failsAtomically(f, () => submit(f, student, 2), /window|deadline|closed|time|expired/);
  assert.deepEqual(officialRecords(f), []);
});

test('identity, role and per-student read access survive caller-supplied UID and invalid response attempts', async () => {
  const f = await setup();
  await start(f, student);
  await failsAtomically(f, () => act(f, student, 'saveAnswers', {
    expectedRevision: 1, answers: {q1: 'not an option'}}), /answer|option|choice/);
  await failsAtomically(f, () => act(f, student, 'saveAnswers', {
    expectedRevision: 1, answers: {unknown_question: 'my answer'}}), /answer|question/);
  await submit(f, student);
  await failsAtomically(f, () => view(f, classmate, student.uid), /permission|owner|invalid|forbidden/);
  await failsAtomically(f, () => mark(f, classmate, markRow(student, 2)), /permission|role|staff/);
  assert.ok(!JSON.stringify(await act(f, student, 'view')).includes('private-marker-rubric'));
  f.identities.get(student.uid).disabled = true;
  await failsAtomically(f, () => mark(f, teacher, markRow(student, 2)), /unverified|permission|disabled/);
});

test('the official register rejects a staged percentage that no longer matches the audited marking', async () => {
  const f = await setup();
  await submitted(f);
  await mark(f, teacher, markRow(student, 2));
  const [pending] = officialRecords(f);
  pending.pending.record.percent = 100;
  pending.pending.record.result = 'passed';
  f.db.put(root + '/academy_official_results/' + pending.recordId, pending);
  await failsAtomically(f, () => decision(f, reviewer, 'approve', student, 3),
    /integrity|drift|mismatch|tamper|provenance/);
  assert.equal(officialRecords(f)[0].current, null);
  assert.ok(!(await view(f, student)).official);
});

test('enrollment retirement after check-in blocks a new start even when the approved sheet still lists the learner', async () => {
  const f = await setup();
  await f.departmentRecord('enroll_1', 'enrollment', null, 'retire', 3);
  await failsAtomically(f, () => start(f, student), /enrollment|enrolled|eligible|membership/);
  assert.deepEqual(officialRecords(f), []);
});

test('a repeated start reuses the same attempt and read-only staff cannot alter its answers or grade', async () => {
  const f = await setup();
  await start(f, student);
  await act(f, student, 'saveAnswers', {expectedRevision: 1, answers: {q2: 'Private partial answer'}});
  await start(f, student);
  const attempt = await view(f, student);
  assert.equal(attempt.revision, 2);
  assert.deepEqual(attempt.answers, {q2: 'Private partial answer'});
  assert.deepEqual((await view(f, teacher, student.uid)).answers, {});
  await failsAtomically(f, () => submit(f, teacher, 2), /permission/);
  await submit(f, student, 2);
  const grantPath = [...f.db.rows].find(([key, doc]) =>
    key.includes('/academy_department_access/') && doc.userUid === teacher.uid)[0];
  f.db.put(grantPath, {...f.db.rows.get(grantPath), rights: ['view']});
  await failsAtomically(f, () => mark(f, teacher, markRow(student, 3)), /permission/);
});

test('an independently approved holiday that removes the session prevents publication from the previous attendance sheet', async () => {
  const f = await setup();
  await submitted(f);
  await mark(f, teacher, markRow(student, 2));
  await f.departmentRecord('holiday_closure', 'holiday', {
    title: 'Campus closure', termId: 'term_1', date: '2026-11-17', reason: 'Emergency closure of the building',
  });
  await failsAtomically(f, () => decision(f, reviewer, 'approve', student, 3), /attendance_occurrence_mismatch/);
  assert.equal(officialRecords(f)[0].current, null);
});

test('an audited enrollment dated after the sitting prevents marking despite active membership and present attendance', async () => {
  const f = await setup();
  await submitted(f);
  await f.departmentRecord('enroll_1', 'enrollment', {
    studentUid: student.uid, cohortId: 'cohort_1', enrolledOn: '2026-11-18', sourceReference: 'registrar-updated-start',
  }, 'upsert', 3);
  await failsAtomically(f, () => mark(f, teacher, markRow(student, 2)), /enrollment|enrolled/);
  assert.deepEqual(officialRecords(f), []);
});

test('a registered learner sees the published schedule before roll call while the questions and sitting require attendance', async () => {
  const f = await setup();
  const sheetPath = root + '/academy_department_attendance/' + f.attendanceId;
  f.db.rows.delete(sheetPath);
  for (const key of f.db.rows.keys()) {
    if (key.startsWith(root + '/academy_department_attendance_audit/' + f.attendanceId + '_r')) f.db.rows.delete(key);
  }
  f.state.time = '2026-11-16T18:00:00.000Z';
  const desk = await act(f, student, 'view');
  assert.equal(desk.exam.title, 'Algebra final');
  assert.deepEqual(desk.exam.questions, []);
  assert.equal(desk.attempt, null);
  await failsAtomically(f, () => act(f, outsider, 'view'), /enrollment|membership/);
  f.state.time = '2026-11-17T06:20:00.000Z';
  await failsAtomically(f, () => start(f, student), /approved_exam_attendance_required/);
});

test('student portal and appeal require the published official record and its approval receipt', async () => {
  const f = await setup();
  await approved(f);
  const visible = await view(f, student);
  assert.equal(visible.official.markerUid, undefined);
  assert.equal(visible.official.reviewerUid, undefined);
  const record = officialRecords(f)[0];
  f.db.rows.delete(root + '/academy_official_audit/' + record.current.approvalAuditId);
  await assert.rejects(() => view(f, student), /tampered_or_unapproved/);
  await failsAtomically(f, () => act(f, student, 'appeal', {expectedRevision: 4, reason}),
    /tampered_or_unapproved/);
});

test('a late switch to another authenticated student account cannot take over an open command', async () => {
  const f = await setup();
  await failsAtomically(f, () => act(f, classmate, 'start', {expectedActorUid: student.uid}),
    /permission_denied/);
  assert.deepEqual(await act(f, student, 'start', {expectedActorUid: student.uid}), {ok: true});
});

test('resuming an unfinished sitting rechecks the current approved registration', async () => {
  const f = await setup();
  await start(f, student);
  await f.departmentRecord('enroll_1', 'enrollment', null, 'retire', 3);
  await assert.rejects(() => view(f, student), /active_course_enrollment_required/);
});

test('answers cannot be saved or submitted against a different exam revision', async () => {
  const f = await setup();
  await start(f, student);
  const entry = [...f.db.rows.entries()].find(([k,v]) => v.studentUid === student.uid && v.status === 'in_progress' && v.examRevision != null);
  assert.ok(entry);
  f.db.rows.set(entry[0], {...entry[1], examRevision: entry[1].examRevision - 1});
  await failsAtomically(f, () => act(f,student,'saveAnswers',{expectedRevision:1,answers:{q1:'four'}}), /attempt_context_changed/);
  await failsAtomically(f, () => submit(f,student), /attempt_context_changed/);
});


test('student progress counts saved answers, not correctness, and is private', async () => {
  const f = await setup();
  await start(f, student);
  assert.deepEqual((await view(f, student)).progress, {total: 2, answered: 0, remaining: 2, percent: 0});
  await act(f, student, 'saveAnswers', {expectedRevision: 1, answers: {q1: 'four', q2: '   '}});
  assert.deepEqual((await view(f, student)).progress, {total: 2, answered: 1, remaining: 1, percent: 50});
  const staff = await view(f, teacher, student.uid);
  assert.equal(staff.progress, undefined);
  assert.deepEqual(staff.answers, {});
  await act(f, student, 'saveAnswers', {expectedRevision: 2, answers: {}});
  assert.deepEqual((await view(f, student)).progress, {total: 2, answered: 0, remaining: 2, percent: 0});
  await submit(f, student, 3);
  const sealed = await view(f, student);
  assert.deepEqual(sealed.progress, {total: 2, answered: 2, remaining: 0, percent: 100});
  assert.equal(sealed.official, null);
});

test('repeated and stale submissions cannot modify the sealed answers or audit', async () => {
  const f = await setup();
  await submitted(f);
  await failsAtomically(f, () => submit(f, student, 1), /revision_conflict/);
  await failsAtomically(f, () => submit(f, student, 2), /submission_locked/);
  await failsAtomically(f, () => act(f, student, 'submit', {expectedRevision: 2, answers: {q1: 'five'}}), /submission_locked/);
  assert.deepEqual((await view(f, student)).answers, complete);
});
