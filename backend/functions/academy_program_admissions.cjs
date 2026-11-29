'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {runProgramAdmissions}=require('./academy_program_admissions_transaction.cjs');

exports.academyProgramAdmissions=onCall({
  region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:60,
},async request=>{
  try {
    await requireInstitutionSession(request.auth);
    return await runProgramAdmissions({db:getFirestore(),auth:request.auth,
      input:request.data||{},getUser:uid=>getAuth().getUser(uid),
      now:()=>new Date(),serverTimestamp:()=>FieldValue.serverTimestamp()});
  } catch(error) {
    const message=String(error?.message||'');
    if(message==='permission_denied'||message==='unverified_program_student'||
        error.code==='auth/user-not-found')throw new HttpsError('permission-denied',message||'permission_denied');
    if(message==='revision_conflict')throw new HttpsError('aborted',message);
    if(/^[a-z][a-z_]+$/.test(message))throw new HttpsError('failed-precondition',message);
    throw new HttpsError('internal','program_admissions_failed');
  }
});
