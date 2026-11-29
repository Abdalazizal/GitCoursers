'use strict';
const assert = require('node:assert/strict');
const test = require('node:test');
const {randomUUID} = require('node:crypto');
const {setup} = require('../test/fixtures/exam_workflow.cjs');
const {feedbackJourney} = require('../test/fixtures/exam_feedback_journey.cjs');
const host = process.env.FIRESTORE_EMULATOR_HOST;

test('Firestore commits private keys, reviewed suggestions and independently revised outcome feedback', {
  timeout: 180000, skip: !host && 'Start the local Firestore emulator',
}, async () => {
  assert.match(host, /^(?:127\.0\.0\.1|localhost|\[::1\]):[1-9]\d{0,4}$/);
  const {Firestore, FieldValue} = require('firebase-admin/firestore');
  const db = new Firestore({projectId:'demo-shca-rules', host, ssl:false});
  const tenant = 'exam_feedback_' + randomUUID().replaceAll('-','');
  const root = db.collection('institutions').doc(tenant);
  const stamp = () => FieldValue.serverTimestamp();
  try {
    const f = await setup({db, tenant, stamp, seed:(path,row) => {
      assert.ok(path.startsWith(root.path + '/'));
      return db.doc(path).create(row);
    }});
    await feedbackJourney(f, stamp);
  } finally {
    try { await db.recursiveDelete(root); } finally { await db.terminate(); }
  }
});
