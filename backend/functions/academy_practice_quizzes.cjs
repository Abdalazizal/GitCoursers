'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runPracticeQuiz}=require('./academy_practice_quizzes_transaction.cjs');
exports.academyPracticeQuiz=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try {
    if(!request.auth?.uid)throw new Error('permission_denied');
    const identity=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,identity);
    assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
    return await runPracticeQuiz({db:getFirestore(),auth:request.auth,
      input:request.data||{},serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(e){
    const message=String(e?.message||'practice_quiz_failed');
    if(['permission_denied','separation_of_duties','program_admission_required',
      'active_course_enrollment_required','course_record_audit_failed'].includes(message))
      throw new HttpsError('permission-denied',message);
    if(message==='revision_conflict')throw new HttpsError('aborted',message);
    throw new HttpsError('failed-precondition',/^[a-z][a-z_]+$/.test(message)
      ?message:'practice_quiz_failed');
  }
});
