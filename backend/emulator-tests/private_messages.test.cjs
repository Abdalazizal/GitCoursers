'use strict';
// V6.207 private messages on the Firestore emulator (Admin SDK, like the exam
// desk test). Only the Auth lookup and the clock are injected.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {runPrivateMessages} = require('../functions/academy_private_messages_service.cjs');

const host = process.env.FIRESTORE_EMULATOR_HOST;
test('private messages: send, inbox, read, report and admin decision', {
  timeout: 120_000,
  skip: !host && 'Set FIRESTORE_EMULATOR_HOST via firebase emulators:exec',
}, async () => {
  const local = /^(?:127\.0\.0\.1|localhost|\[::1\]):([1-9]\d{0,4})$/.exec(host);
  assert.ok(local, 'Only a loopback Firestore emulator is allowed');
  const {Firestore} = require('firebase-admin/firestore');
  const db = new Firestore({projectId: 'demo-shca-rules', host, ssl: false});
  const inst = 'pm_test_' + randomUUID().replaceAll('-', '');
  const users = {
    student: {uid: 'student1', email: 'student1@school.org', role: 'student'},
    other: {uid: 'student2', email: 'student2@school.org', role: 'student'},
    teacher: {uid: 'teacher1', email: 'teacher1@school.org', role: 'teacher'},
    admin: {uid: 'admin1', email: 'admin1@school.org', role: 'admin'},
  };
  const record = u => ({uid: u.uid, email: u.email, emailVerified: true, disabled: false,
    customClaims: {institutionId: inst, role: u.role}});
  const lookup = async q => {
    const u = Object.values(users).find(x => q.uid ? x.uid === q.uid : x.email === q.email);
    if (!u) throw Error('message_recipient_unavailable');
    return record(u);
  };
  const auth = u => ({uid: u.uid, token: {institutionId: inst, role: u.role, email_verified: true}});
  let now = Date.UTC(2026, 10, 29, 10);
  const run = (u, input) => runPrivateMessages({db, auth: auth(u), input: {institutionId: inst, ...input},
    sender: record(u), lookup, nowMs: now++});
  try {
    const sent = await run(users.student, {action: 'send', toEmail: 'TEACHER1@school.org', text: 'سؤال عن الواجب'});
    assert.match(sent.conversationId, /^pm_/);
    assert.equal(sent.seq, 1);
    await assert.rejects(run(users.student, {action: 'send', toUid: 'student2', text: 'مرحبا'}),
      /message_students_not_allowed/);

    const reply = await run(users.teacher, {action: 'send', toUid: 'student1', text: 'سأشرحه غدًا'});
    assert.equal(reply.conversationId, sent.conversationId, 'same conversation both ways');
    assert.equal(reply.seq, 2);

    const studentInbox = await run(users.student, {action: 'inbox'});
    assert.equal(studentInbox.items[0].unread, 1);
    assert.equal(studentInbox.items[0].otherLabel, 'teacher1@school.org');
    const thread = await run(users.student, {action: 'read', conversationId: sent.conversationId});
    assert.deepEqual(thread.items.map(m => m.seq), [1, 2]);
    assert.equal((await run(users.student, {action: 'inbox'})).items[0].unread, 0, 'read resets unread');

    // Outsiders cannot read; nobody reports their own message; reports go to admins.
    await assert.rejects(run(users.other, {action: 'read', conversationId: sent.conversationId}),
      /message_conversation_not_found/);
    await assert.rejects(run(users.teacher, {action: 'report', conversationId: sent.conversationId, seq: 2,
      reason: 'رسالتي أنا للاختبار'}), /message_own_report/);
    const report = await run(users.student, {action: 'report', conversationId: sent.conversationId, seq: 2,
      reason: 'محتوى غير لائق في الرسالة'});
    await assert.rejects(run(users.student, {action: 'report', conversationId: sent.conversationId, seq: 2,
      reason: 'محتوى غير لائق في الرسالة'}), /message_already_reported/);
    await assert.rejects(run(users.teacher, {action: 'reports'}), /permission_denied/);
    const queue = await run(users.admin, {action: 'reports'});
    assert.equal(queue.items.length, 1);
    await run(users.admin, {action: 'resolveReport', reportId: report.reportId, decision: 'confirm',
      reason: 'تأكد البلاغ بعد المراجعة'});
    const after = await run(users.student, {action: 'read', conversationId: sent.conversationId});
    assert.equal(after.items[1].text, 'أُخفيت هذه الرسالة بعد بلاغ.');
    assert.equal((await run(users.admin, {action: 'reports'})).items.length, 0);

    // The per-hour limit holds across requests.
    // The teacher already sent 1; 29 more reach the limit of 30 per hour.
    for (let i = 2; i <= 30; i++) await run(users.teacher, {action: 'send', toUid: 'student1', text: `رسالة ${i}`});
    await assert.rejects(run(users.teacher, {action: 'send', toUid: 'student1', text: 'زائدة'}),
      /message_rate_limited/);
  } finally {
    try { await db.recursiveDelete(db.collection('institutions').doc(inst)); } finally { await db.terminate(); }
  }
});
