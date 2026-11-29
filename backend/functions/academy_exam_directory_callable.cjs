'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError} = require('firebase-functions/v2/https');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore} = require('firebase-admin/firestore');
const {runExamDirectory} = require('./academy_exam_directory.cjs');

exports.academyExamDirectory = onCall({
  region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:60,
}, async request => {
  try {
    await requireInstitutionSession(request.auth);
    return await runExamDirectory({db:getFirestore(),auth:request.auth,input:request.data,
      getUser:uid => getAuth().getUser(uid)});
  } catch (err) {
    const message = String(err?.message || '');
    if (message.includes('permission') || err.code === 'auth/user-not-found')
      throw new HttpsError('permission-denied','permission_denied');
    if (/^[a-z][a-z_]+$/.test(message)) throw new HttpsError('failed-precondition',message);
    throw new HttpsError('internal','exam_directory_failed');
  }
});
