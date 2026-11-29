'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall, HttpsError} = require('firebase-functions/v2/https');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore} = require('firebase-admin/firestore');
const {runExamDesk} = require('./academy_exam_lifecycle.cjs');

exports.academyExamDesk = onCall({
  region: 'us-central1', enforceAppCheck: true, maxInstances: 10, timeoutSeconds: 90,
}, async request => {
  try {
    await requireInstitutionSession(request.auth);
    return await runExamDesk({db: getFirestore(), auth: request.auth, input: request.data,
      now: () => new Date().toISOString(), getUser: uid => getAuth().getUser(uid)});
  } catch (error) {
    const message = String(error?.message || '');
    if (message === 'revision_conflict') throw new HttpsError('aborted', message);
    if (message === 'separation_of_duties') throw new HttpsError('permission-denied', message);
    if (message.includes('permission') ||
        error.code === 'auth/user-not-found') throw new HttpsError('permission-denied', 'permission_denied');
    if (/^[a-z][a-z_]+$/.test(message)) throw new HttpsError('failed-precondition', message);
    throw new HttpsError('internal', 'exam_request_failed');
  }
});
