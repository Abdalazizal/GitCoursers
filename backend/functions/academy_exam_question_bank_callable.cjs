'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall, HttpsError} = require('firebase-functions/v2/https');
const {getFirestore} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {runExamQuestionBank} = require('./academy_exam_question_bank.cjs');

exports.academyExamQuestionBank = onCall({
  region: 'us-central1', enforceAppCheck: true, maxInstances: 10, timeoutSeconds: 45,
}, async request => {
  try {
    await requireInstitutionSession(request.auth);
    return await runExamQuestionBank({db: getFirestore(), auth: request.auth, input: request.data,
      getUser: uid => getAuth().getUser(uid)});
  } catch (error) {
    const message = String(error?.message || '');
    if (message.includes('permission') || error.code === 'auth/user-not-found' || !request.auth) {
      throw new HttpsError('permission-denied', 'permission_denied');
    }
    if (message === 'not_found') throw new HttpsError('not-found', message);
    if (message === 'revision_conflict') throw new HttpsError('aborted', message);
    if (/^[a-z][a-z_]+$/.test(message)) throw new HttpsError('failed-precondition', message);
    throw new HttpsError('internal', 'question_bank_failed');
  }
});
