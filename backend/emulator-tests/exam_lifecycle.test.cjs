'use strict';

// Run with the repository's npm run test:rules, or the Firestore emulator alone.
// Only the Auth directory and clock are injected. Department approval, attendance,
// attempts, batch marking, appeal and official results use Admin SDK transactions.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {setup, examId} = require('../test/fixtures/exam_workflow.cjs');
const {runExamDesk} = require('../functions/academy_exam_lifecycle.cjs');
const {officialId} = require('../functions/academy_exam_official.cjs');
const {assertAuditChain, assertApprovedProvenance} = require('../functions/academy_internal_results_logic.cjs');
const {digest} = require('../functions/academy_examination_logic.cjs');

const host = process.env.FIRESTORE_EMULATOR_HOST;
test('Firestore emulator resolves concurrent answer saves, rolls back a batch and publishes only independently reviewed revisions', {
  timeout: 180_000,
  skip: !host && 'Set FIRESTORE_EMULATOR_HOST via firebase emulators:exec',
}, async () => {
  // Verify the endpoint before loading/constructing any Admin client. Set the
  // demo project and client host explicitly, ignoring any user ADC project.
  const local = /^(?:127\.0\.0\.1|localhost|\[::1\]):([1-9]\d{0,4})$/.exec(host);
  assert.ok(local && Number(local[1]) <= 65535, 'Only a loopback Firestore emulator is allowed');
  const {Firestore, FieldValue} = require('firebase-admin/firestore');
  const db = new Firestore({projectId: 'demo-shca-rules', host, ssl: false});
  const institutionId = 'exam_test_' + randomUUID().replaceAll('-', '');
  const root = db.collection('institutions').doc(institutionId);
  try {
    const f = await setup({db, tenant: institutionId, stamp: () => FieldValue.serverTimestamp(),
      seed: (path, row) => {
        assert.ok(path.startsWith(root.path + '/'));
        return db.doc(path).create(row);
      }});
    const {student, classmate, teacher, reviewer, appealReviewer, rechecker, finalReviewer} = f.people;
    const act = (auth, action, data = {}) => runExamDesk({
      db, auth, getUser: f.getUser, now: f.now, input: {institutionId, examId, action, ...data},
    });
    const read = async auth => (await act(auth, 'view')).attempt;
    const getOfficial = auth => root.collection('academy_official_results').doc(officialId(examId, auth.uid)).get();
    const markRow = (actor, expectedRevision, score) => ({
      studentUid: actor.uid, expectedRevision, marks: {q2: score, q1: 4},
    });
    const reason = 'The explanation merits a separate review.';

    // Timestamp materialization and map reordering must preserve the definition digest.
    const stored = (await root.collection('academy_examinations').doc(examId).get()).data();
    assert.ok(stored.updatedAt.toMillis() > 0);
    const audit = (await root.collection('academy_examination_audit').doc(examId + '_r3').get()).data();
    const {updatedAt, ...definition} = stored;
    assert.equal(digest(definition), audit.digest);

    for (const learner of [student, classmate]) await act(learner, 'start');
    const saves = await Promise.allSettled(['four', 'five'].map(q1 => act(student, 'saveAnswers', {
      expectedRevision: 1, answers: {q2: 'Saved independently', q1},
    })));
    assert.deepEqual(saves.map(r => r.status).sort(), ['fulfilled', 'rejected']);
    assert.match(saves.find(r => r.status === 'rejected').reason.message, /revision_conflict/);
    assert.equal((await read(student)).revision, 2);
    const studentKey = officialId(examId, student.uid);
    assert.ok((await root.collection('academy_exam_attempt_audit').doc(studentKey + '_r2').get()).exists);
    assert.ok(!(await root.collection('academy_exam_attempt_audit').doc(studentKey + '_r3').get()).exists);
    for (const [learner, rev] of [[student, 2], [classmate, 1]]) {
      await act(learner, 'submit', {expectedRevision: rev, answers: {q2: 'Two groups.', q1: 'four'}});
    }
    const bad = [markRow(student, 3, 1), markRow(classmate, 2, 7)];
    await assert.rejects(() => act(teacher, 'mark', {rows: bad}), /invalid_mark/);
    assert.equal((await root.collection('academy_official_results').get()).size, 0);
    assert.equal((await root.collection('academy_official_audit').get()).size, 0);
    assert.equal((await read(student)).revision, 3);
    assert.equal((await read(classmate)).revision, 2);

    await act(teacher, 'mark', {rows: [markRow(student, 3, 1), markRow(classmate, 2, 6)]});
    assert.equal((await getOfficial(student)).data().current, null);
    assert.equal((await getOfficial(classmate)).data().current, null);
    await act(reviewer, 'approve', {studentUid: student.uid, expectedRevision: 4});
    assert.equal((await read(student)).official.percent, 50);
    await act(student, 'appeal', {reason, expectedRevision: 5});
    await act(appealReviewer, 'acceptAppeal', {reason, studentUid: student.uid, expectedRevision: 6});
    await act(rechecker, 'mark', {rows: [markRow(student, 7, 4)]});
    assert.equal((await getOfficial(student)).data().current.percent, 50);
    await act(finalReviewer, 'approve', {studentUid: student.uid, expectedRevision: 8});
    const result = (await getOfficial(student)).data();
    const history = await root.collection('academy_official_audit').where('recordId', '==', result.recordId).get();
    const chain = assertAuditChain(result, history.docs.map(d => d.data()));
    assert.deepEqual(chain.filter(e => e.action === 'approve').map(e => e.approvedSnapshot.percent), [50, 80]);
    assertApprovedProvenance({institutionId, recordId: result.recordId, row: result, audit: chain.at(-1)});
    assert.equal((await read(student)).appeal.status, 'rechecked');
    assert.equal((await getOfficial(classmate)).data().current, null);
  } finally {
    try { await db.recursiveDelete(root); } finally { await db.terminate(); }
  }
});
