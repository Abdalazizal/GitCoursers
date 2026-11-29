'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runLearningHallSessions}=require('./academy_learning_hall_sessions_transaction.cjs');
exports.academyLearningHallSessions=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const identity=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,identity);
    assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
    return await runLearningHallSessions({db:getFirestore(),auth:request.auth,input:request.data||{}});
  }catch(error){const message=String(error?.message||'live_session_failed');
    const denied=/permission_denied|disabled_by_policy|admission_required|prerequisite_not_completed|enrollment_required/.test(message);
    throw new HttpsError(denied?'permission-denied':message==='revision_conflict'?'aborted':'failed-precondition',
      /^[a-z][a-z0-9_]+$/.test(message)?message:'live_session_failed');}
});
