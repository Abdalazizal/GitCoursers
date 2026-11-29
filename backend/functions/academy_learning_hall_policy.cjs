'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runLearningHallPolicy}=require('./academy_learning_hall_policy_transaction.cjs');
exports.academyLearningHallPolicy=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const identity=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,identity);
    assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
    return await runLearningHallPolicy({db:getFirestore(),auth:request.auth,input:request.data||{}});
  }catch(err){
    const message=String(err?.message||'learning_hall_policy_failed');
    const denied=/permission_denied|separation_of_duties|cohort_required|not_published/.test(message);
    const aborted=message==='revision_conflict';
    throw new HttpsError(denied?'permission-denied':aborted?'aborted':'failed-precondition',
      /^[a-z][a-z0-9_]+$/.test(message)?message:'learning_hall_policy_failed');
  }
});
