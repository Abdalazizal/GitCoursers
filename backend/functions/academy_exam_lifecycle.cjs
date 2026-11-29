'use strict';
const {txAll}=require('./tx_all.cjs');

const D = require('./academy_department_enterprise_logic.cjs');
const E = require('./academy_examination_logic.cjs');
const M = require('./academy_examination_marking_logic.cjs');
const {readObjectiveKeys} = require('./academy_exam_objective_key.cjs');
const {assertStudent} = require('./academy_internal_results_logic.cjs');
const {officialId, prepareOfficial, reviewOfficial, verifyPublishedGrade} = require('./academy_exam_official.cjs');
const {readExam, assertEligible, assertExamStaff, verifyStudentRegistration} = require('./academy_exam_eligibility.cjs');
const {studentFeedback, publishedMarks} = require('./academy_exam_feedback.cjs');

const fields = {
  view: ['studentUid'], start: ['attendanceId'], saveAnswers: ['answers', 'expectedRevision'],
  submit: ['answers', 'expectedRevision'], appeal: ['reason', 'expectedRevision'],
  suggest: ['studentUid', 'expectedRevision'], mark: ['rows'], approve: ['studentUid', 'expectedRevision'],
  reject: ['studentUid', 'expectedRevision', 'reason'],
  acceptAppeal: ['studentUid', 'expectedRevision', 'reason'],
  rejectAppeal: ['studentUid', 'expectedRevision', 'reason'],
};

function requireThat(condition, message) {
  if (!condition) throw new Error(message);
}

function objectWithKeys(value, keys) {
  return value !== null && typeof value === 'object' && !Array.isArray(value) &&
    Object.keys(value).every(k => keys.includes(k));
}

function validateInput(input) {
  requireThat(input && Object.hasOwn(fields, input.action) &&
    objectWithKeys(input, ['action', 'institutionId', 'examId', 'expectedActorUid', ...fields[input.action]]),
    'invalid_exam_request');
  D.assertInstitution(input.institutionId);
  D.assertId(input.examId);
  if (Object.hasOwn(input, 'studentUid')) D.assertUid(input.studentUid);
  if (Object.hasOwn(input, 'attendanceId')) D.assertId(input.attendanceId);
  if (input.action === 'suggest') {
    D.assertUid(input.studentUid);
    requireThat(Number.isSafeInteger(input.expectedRevision) && input.expectedRevision > 0, 'invalid_revision');
  }
  if (input.action !== 'mark') return;
  requireThat(Array.isArray(input.rows) && input.rows.length > 0 && input.rows.length <= 20,
    'invalid_mark_batch');
  const seen = new Set();
  for (const row of input.rows) {
    requireThat(objectWithKeys(row, ['studentUid', 'expectedRevision', 'marks']), 'invalid_mark_batch');
    D.assertUid(row.studentUid);
    requireThat(!seen.has(row.studentUid), 'duplicate_or_invalid_student');
    seen.add(row.studentUid);
  }
}

function validateAnswers(exam, answers, final) {
  requireThat(answers && typeof answers === 'object' && !Array.isArray(answers) &&
    Buffer.byteLength(JSON.stringify(answers), 'utf8') <= 64000, 'invalid_answers');
  const questions = new Map(exam.questions.map(q => [q.id, q]));
  const pairs = [];
  for (const [key, value] of Object.entries(answers)) {
    const q = questions.get(key);
    requireThat(q && typeof value === 'string' && value.length <= 8000, 'invalid_answer');
    if (!value.trim()) continue;
    if (q.kind === 'multiple_choice') requireThat(q.options.includes(value), 'invalid_option');
    if (q.kind === 'true_false') requireThat(['true', 'false'].includes(value), 'invalid_option');
    pairs.push([key, value]);
  }
  requireThat(!final || pairs.length > 0, 'empty_submission');
  return Object.fromEntries(pairs);
}

function insideWindow(exam, at) {
  const clock = Date.parse(at);
  requireThat(clock >= Date.parse(exam.startAt) && clock < Date.parse(exam.endAt), 'exam_window_closed');
}

function note(value, min) {
  requireThat(typeof value === 'string' && value.trim().length >= min && value.length <= 1000,
    'decision_reason_required');
  return value.trim();
}

async function readAttempt(tx, root, exam, studentUid) {
  const key = officialId(exam.examId, studentUid);
  const ref = root.collection('academy_exam_attempts').doc(key);
  const audit = root.collection('academy_exam_attempt_audit');
  const snap = await tx.get(ref);
  const row = snap.exists ? snap.data() : null;
  if (row) {
    requireThat(row.studentUid === studentUid && row.examId === exam.examId &&
      row.institutionId === exam.institutionId && row.examRevision === exam.revision,
      'attempt_context_changed');
    const event = await tx.get(audit.doc(key + '_r' + row.revision));
    requireThat(event.exists && event.data().digest === D.digestState(row), 'attempt_integrity_failed');
    if (row.official) await verifyPublishedGrade({tx, root, exam, attempt: row});
  }
  return {ref, audit, key, row};
}

function saveAttempt(tx, attempt, row, action, uid, at, reason = null) {
  const revision = (attempt.row?.revision ?? 0) + 1;
  const next = {...row, revision};
  if (action === 'approve') {
    next.publishedMarks = {revision: row.official.revision, marks: row.marks};
  } else if (attempt.row?.official && !next.publishedMarks) {
    const previous = publishedMarks(attempt.row);
    if (previous) next.publishedMarks = previous;
  }
  const event = {examId: row.examId, studentUid: row.studentUid, actorUid: uid, action, at,
    revision, previousRevision: revision - 1, status: row.status, reason, digest: D.digestState(next),
    officialRevision: row.officialRevision};
  // Mark snapshots preserve the per-question awards even after a rejection or recheck.
  if (action === 'mark') event.marks = row.marks;
  if (action === 'submit') event.answerDigest = row.answerDigest;
  tx.set(attempt.ref, next);
  tx.create(attempt.audit.doc(attempt.key + '_r' + revision), event);
}

function expected(row, revision) {
  requireThat(row, 'attempt_not_found');
  requireThat(Number.isSafeInteger(revision) && row.revision === revision, 'revision_conflict');
}

function studentExam(exam, showQuestions, staff) {
  const {examId, title, startAt, endAt, maxPoints, passPoints} = exam;
  const questions = showQuestions ? exam.questions.map(q => {
    const {id, kind, stem, options, points} = q;
    return staff ? {id, kind, stem, options, points, rubric: q.rubric ?? null} :
      {id, kind, stem, options, points};
  }) : [];
  return {examId, title, startAt, endAt, maxPoints, passPoints, questions};
}

function visibleAttempt(row, staff) {
  if (!row) return null;
  const {studentUid, status, revision, attendanceId, startedAt, submittedAt, official, appeal} = row;
  const data = {studentUid, status, revision, attendanceId, startedAt, submittedAt, appeal,
    officialRevision: staff ? row.officialRevision : (official?.revision ?? 0),
    official, answers: staff && status === 'in_progress' ? {} : row.answers};
  if (staff) return {...data, marks: row.marks, markerUid: row.markerUid, markReviewNote: row.markReviewNote ?? null};
  if (official) {
    const {recordId, revision, percent, passed, earned, maxPoints, approvedAt} = official;
    data.official = {recordId, revision, percent, passed, earned, maxPoints, approvedAt};
  }
  if (appeal) {
    const {status, reason, decisionReason, referenceRevision} = appeal;
    data.appeal = {status, reason, decisionReason, referenceRevision};
  }
  return data;
}

function independentOfOriginal(row, uid) {
  requireThat(row.official && ![row.studentUid, row.official.markerUid,
    row.official.reviewerUid].includes(uid), 'separation_of_duties');
}

async function studentChange(ctx, attempt) {
  const {tx, root, auth, exam, input, at} = ctx;
  const row = attempt.row;
  if (input.action === 'appeal') {
    expected(row, input.expectedRevision);
    requireThat(row.status === 'approved' && row.official &&
      row.appeal?.referenceRevision !== row.official.revision, 'appeal_already_open_or_decided');
    const reason = note(input.reason, 15);
    const original = {studentUid: auth.uid, examId: exam.examId, status: 'approved', revision: row.official.revision};
    const appeal = M.appealPlan({auth, exam, studentUid: auth.uid, original, reason,
      expectedRevision: row.official.revision});
    saveAttempt(tx, attempt, {...row, appeal}, input.action, auth.uid, at, reason);
    return;
  }
  insideWindow(exam, at);
  const eligibility = await assertEligible({tx, root, auth, exam, studentUid: auth.uid,
    attendanceId: row?.attendanceId ?? input.attendanceId, right: null});
  if (row) requireThat(row.enrollmentRecordId === eligibility.courseVerification.enrollmentRecordId,
    'attempt_enrollment_changed');
  if (input.action === 'start') {
    if (row) {
      requireThat(row.status === 'in_progress', 'attempt_already_submitted');
      return;
    }
    saveAttempt(tx, attempt, {examId: exam.examId, examRevision: exam.revision,
      institutionId: exam.institutionId, studentUid: auth.uid, attendanceId: eligibility.attendanceId,
      enrollmentRecordId: eligibility.courseVerification.enrollmentRecordId,
      status: 'in_progress', startedAt: at, submittedAt: null, answers: {}, marks: null,
      markerUid: null, official: null, officialRevision: 0, appeal: null}, 'start', auth.uid, at);
    return;
  }
  expected(row, input.expectedRevision);
  requireThat(row.status === 'in_progress', 'submission_locked');
  const final = input.action === 'submit';
  const answers = validateAnswers(exam, input.answers, final);
  const next = final ? {...row, answers, answerDigest: D.digestState({answers}),
    submittedAt: at, status: 'submitted'} : {...row, answers};
  saveAttempt(tx, attempt, next, input.action, auth.uid, at);
}

async function checkMarkingEligibility(ctx, row, revision, student) {
  const {tx, root, auth, exam} = ctx;
  expected(row, revision);
  requireThat(['submitted', 'recheck_required'].includes(row.status) && row.submittedAt &&
    row.answerDigest === D.digestState({answers: row.answers}), 'submitted_answers_required');
  const studentUid = row.studentUid;
  requireThat(auth.uid !== studentUid, 'separation_of_duties');
  if (row.status === 'recheck_required') independentOfOriginal(row, auth.uid);
  assertStudent(student, studentUid, exam.institutionId);
  const {disciplineId, courseVerification} = await assertEligible({tx, root, auth, exam, studentUid,
    attendanceId: row.attendanceId, right: 'edit'});
  requireThat(row.enrollmentRecordId === courseVerification.enrollmentRecordId, 'attempt_enrollment_changed');
  return disciplineId;
}

async function suggestMarks(ctx, row, student) {
  const {tx, root, exam, input} = ctx;
  await checkMarkingEligibility(ctx, row, input.expectedRevision, student);
  const keys = await readObjectiveKeys(tx, root, exam);
  const awards = [];
  const manualQuestionIds = [];
  for (const question of exam.questions) {
    if (['multiple_choice', 'true_false'].includes(question.kind) && Object.hasOwn(keys, question.id)) {
      const correct = Object.hasOwn(row.answers, question.id) && row.answers[question.id] === keys[question.id];
      awards.push([question.id, correct ? question.points : 0]);
    } else {
      manualQuestionIds.push(question.id);
    }
  }
  return {examId: exam.examId, studentUid: row.studentUid, revision: row.revision,
    suggestedMarks: Object.fromEntries(awards), manualQuestionIds, available: awards.length > 0};
}

async function markBatch(ctx, students) {
  const {tx, root, auth, exam, input, at} = ctx;
  // No mutation until every candidate's enrollment, submitted answers and official record are verified.
  // txAll, not Promise.all: when one row fails, the other rows' transactional reads must finish before
  // the callback rejects, or they land after the rollback and hold locks (see tx_all.cjs).
  const pending = await txAll(input.rows.map(async proposal => {
    const studentUid = proposal.studentUid;
    const attempt = await readAttempt(tx, root, exam, studentUid);
    const row = attempt.row;
    const student = students.get(studentUid);
    const disciplineId = await checkMarkingEligibility(ctx, row, proposal.expectedRevision, student);
    const grade = E.gradePolicy(exam, proposal.marks);
    const official = await prepareOfficial({tx, root, auth, exam, studentUid, disciplineId,
      grade, expectedOfficialRevision: row.officialRevision, reason: row.appeal?.decisionReason, at, student});
    return {official, attempt, next: {...row, marks: proposal.marks, markerUid: auth.uid,
      status: 'marked', markReviewNote: null, officialRevision: official.revision}};
  }));
  for (const {official, attempt, next} of pending) {
    official.write();
    saveAttempt(tx, attempt, next, 'mark', auth.uid, at);
  }
}

async function staffChange(ctx, attempt, student) {
  const {tx, root, auth, exam, input, at} = ctx;
  const row = attempt.row;
  expected(row, input.expectedRevision);
  const studentUid = row.studentUid;
  requireThat(auth.uid !== studentUid && auth.token.role === 'admin', 'permission_denied');
  if (['acceptAppeal', 'rejectAppeal'].includes(input.action)) {
    independentOfOriginal(row, auth.uid);
    requireThat(row.status === 'approved' && row.appeal?.referenceRevision === row.official.revision,
      'invalid_appeal_state');
    const reason = note(input.reason, 12);
    const accept = input.action === 'acceptAppeal';
    const decision = M.appealDecision({auth, appeal: row.appeal,
      action: accept ? 'accept_for_recheck' : 'reject', reason});
    saveAttempt(tx, attempt, {...row, status: accept ? 'recheck_required' : 'approved',
      appeal: decision}, input.action, auth.uid, at, reason);
    return;
  }
  requireThat(row.status === 'marked' && row.marks, 'persisted_marks_required');
  requireThat(auth.uid !== row.markerUid, 'separation_of_duties');
  if (row.official) independentOfOriginal(row, auth.uid);
  const approve = input.action === 'approve';
  const reason = approve ? null : note(input.reason, 12);
  let courseVerification = null;
  let marked = null;
  const grade = E.gradePolicy(exam, row.marks);
  if (approve) {
    const evidence = await assertEligible({tx, root, auth, exam, studentUid,
      attendanceId: row.attendanceId, right: 'approve'});
    courseVerification = evidence.courseVerification;
    marked = {percent: grade.percent, passed: grade.passed, markerUid: row.markerUid,
      disciplineId: evidence.disciplineId, mode: row.official ? 'correction' : 'initial'};
    requireThat(row.enrollmentRecordId === courseVerification.enrollmentRecordId, 'attempt_enrollment_changed');
  }
  const result = await reviewOfficial({tx, root, auth, exam, studentUid,
    expectedOfficialRevision: row.officialRevision, action: input.action, at, student, courseVerification, marked});
  const next = {...row, officialRevision: result.revision, status: approve ? 'approved' :
    (row.official ? 'recheck_required' : 'submitted')};
  if (approve) {
    next.official = {recordId: result.recordId, revision: result.revision,
      percent: grade.percent, passed: grade.passed, earned: grade.earned, maxPoints: grade.maxPoints,
      markerUid: row.markerUid, reviewerUid: auth.uid, approvedAt: at};
    if (row.appeal) next.appeal = {...row.appeal, status: 'rechecked', resolvedRevision: result.revision};
  }
  next.markReviewNote = reason;
  result.write();
  saveAttempt(tx, attempt, next, input.action, auth.uid, at, reason);
}

async function runExamDesk({db, auth, input, now, getUser}) {
  validateInput(input);
  const {institutionId, examId, action} = input;
  const role = auth?.token?.role;
  const staff = ['teacher', 'admin'].includes(role);
  requireThat(auth && auth.token?.email_verified === true && auth.token?.institutionId === institutionId &&
    (staff || role === 'student'), 'permission_denied');
  D.assertUid(auth.uid);
  if (Object.hasOwn(input, 'expectedActorUid')) {
    requireThat(input.expectedActorUid === auth.uid, 'permission_denied');
  }
  const actor = await getUser(auth.uid);
  requireThat(actor && actor.uid === auth.uid && actor.emailVerified && !actor.disabled &&
    actor.customClaims?.role === role && actor.customClaims?.institutionId === institutionId, 'permission_denied');
  const studentActions = ['start', 'saveAnswers', 'submit', 'appeal'];
  if (action !== 'view') requireThat(staff !== studentActions.includes(action), 'permission_denied');
  if (!staff && input.studentUid !== undefined) requireThat(input.studentUid === auth.uid, 'permission_denied');
  if (['approve', 'reject', 'acceptAppeal', 'rejectAppeal'].includes(action)) {
    requireThat(role === 'admin', 'permission_denied');
    D.assertUid(input.studentUid);
  }
  const root = db.collection('institutions').doc(institutionId);
  return db.runTransaction(async tx => {
    const exam = await readExam({tx, root, examId, institutionId});
    const at = now();
    requireThat(typeof at === 'string' && Number.isFinite(Date.parse(at)), 'invalid_server_time');
    const ctx = {tx, root, auth, input, exam, at};
    if (staff) await assertExamStaff({tx, root, auth, exam,
      right: action === 'view' ? 'view' : ['mark', 'suggest'].includes(action) ? 'edit' : 'approve'});
    if (action === 'mark') {
      const students = new Map(await txAll(input.rows.map(async ({studentUid}) =>
        [studentUid, await getUser(studentUid)])));
      await markBatch(ctx, students);
    } else {
      const uid = staff ? input.studentUid : auth.uid;
      const attempt = uid ? await readAttempt(tx, root, exam, uid) : null;
      if (action === 'view') {
        if (!staff && !attempt.row) {
          await verifyStudentRegistration({tx, root, auth, exam, studentUid: uid});
        } else if (!staff && attempt.row.status === 'in_progress') {
          const proof = await assertEligible({tx, root, auth, exam, studentUid: uid,
            attendanceId: attempt.row.attendanceId, right: null});
          requireThat(proof.courseVerification.enrollmentRecordId === attempt.row.enrollmentRecordId,
            'attempt_enrollment_changed');
        }
        const visible = visibleAttempt(attempt?.row, staff);
        if (!staff && visible) {
          const total = exam.questions.length;
          const answered = exam.questions.filter(q => typeof attempt.row.answers?.[q.id] === 'string' &&
            attempt.row.answers[q.id].trim().length > 0).length;
          visible.progress = {total, answered, remaining: total - answered,
            percent: total ? Math.round(answered * 100 / total) : null};
        }
        if (!staff && visible?.official) {
          const feedback = studentFeedback(exam, attempt.row, at);
          if (feedback) visible.feedback = feedback;
        }
        return {role, serverNow: at, exam: studentExam(exam, staff || !!attempt?.row, staff),
          attempt: visible};
      }
      if (action === 'suggest') return suggestMarks(ctx, attempt.row, await getUser(uid));
      if (staff) await staffChange(ctx, attempt, action === 'approve' ? await getUser(uid) : null);
      else await studentChange(ctx, attempt);
    }
    return {ok: true};
  });
}

module.exports = {runExamDesk};
