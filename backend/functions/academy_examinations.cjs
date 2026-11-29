'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError} = require('firebase-functions/v2/https');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore,FieldValue} = require('firebase-admin/firestore');
const {runExamStudio,saveExam,decideExam} = require('./academy_exam_studio.cjs');
const options = {region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:60};

function callable(handler) {
  return onCall(options,async request => {
    try {
      await requireInstitutionSession(request.auth);
      return await handler({db:getFirestore(),auth:request.auth,input:request.data,
        getUser:uid => getAuth().getUser(uid),serverTimestamp:() => FieldValue.serverTimestamp()});
    } catch (error) {
      const message = String(error.message || '');
      if (error.code === 'auth/user-not-found') throw new HttpsError('permission-denied','permission_denied');
      if (!/^[a-z_]+$/.test(message)) throw new HttpsError('internal','exam_studio_failed');
      const code = message === 'revision_conflict' ? 'aborted' : message === 'not_found' ? 'not-found' :
        message.includes('permission') || message === 'separation_of_duties' ? 'permission-denied' : 'failed-precondition';
      throw new HttpsError(code,message);
    }
  });
}

exports.academyExaminationSave = callable(saveExam);
exports.academyExaminationDecision = callable(decideExam);
exports.academyExaminationStudio = callable(runExamStudio);
