'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {logger}=require('firebase-functions');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runTrainingReminder,runDueReminders}=require('./academy_training_reminders_transaction.cjs');
exports.academyTrainingReminder=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw new Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await runTrainingReminder({db:getFirestore(),auth:request.auth,
      input:request.data||{},serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(err){
    const message=String(err?.message||'training_reminder_failed');
    if(['permission_denied','active_course_enrollment_required','program_admission_required']
      .includes(message))throw new HttpsError('permission-denied',message);
    if(message==='revision_conflict')throw new HttpsError('aborted',message);
    throw new HttpsError('failed-precondition',
      /^[a-z][a-z_]+$/.test(message)?message:'training_reminder_failed');
  }
});
// Opt-in reminders are checked every six hours; this is NOT device push.
// Alert UTC day before assignment date when the current account/enrolment remain valid.
exports.academyTrainingDeadlineTick=onSchedule({schedule:'every 6 hours',timeZone:'Etc/UTC',
  region:'us-central1',maxInstances:1,timeoutSeconds:540},async()=>{
  const result=await runDueReminders({db:getFirestore(),
    fetchUser:uid=>getAuth().getUser(uid),
    serverTimestamp:()=>FieldValue.serverTimestamp()});
  logger.info('Training reminder tick',result);
  if(result.failed)throw new Error('training_reminder_partial_failure');
});
