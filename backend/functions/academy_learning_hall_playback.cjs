'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runPlayback}=require('./academy_learning_hall_playback_transaction.cjs');
exports.academyLearningHallPlayback=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:60},async request=>{
 try{
  if(!request.auth?.uid)throw Error('permission_denied');
  const identity=await getAuth().getUser(request.auth.uid);
  checkInstitutionSession(request.auth,identity);
  assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
  return await runPlayback({db:getFirestore(),auth:request.auth,input:request.data||{}});
 }catch(err){
  const message=String(err?.message||'playback_failed');
  const denied=/permission_denied|enrollment_required|admission_required|prerequisite_not_completed|not_published/.test(message);
  throw new HttpsError(denied?'permission-denied':'failed-precondition',
   /^[a-z][a-z0-9_]+$/.test(message)?message:'playback_failed');
 }
});
