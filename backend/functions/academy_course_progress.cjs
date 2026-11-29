'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runCourseProgress}=require('./academy_course_progress_transaction.cjs');
exports.academyCourseProgress=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw new Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await runCourseProgress({db:getFirestore(),auth:request.auth,
      input:request.data||{}});
  }catch(err){
    const message=String(err?.message||'course_progress_failed');
    if(['permission_denied','program_admission_required',
        'active_course_enrollment_required','course_record_audit_failed'].includes(message))
      throw new HttpsError('permission-denied',message);
    throw new HttpsError('failed-precondition',
      /^[a-z][a-z_]+$/.test(message)?message:'course_progress_failed');
  }
});
