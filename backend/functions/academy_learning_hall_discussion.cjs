'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runLearningHallDiscussion}=require('./academy_learning_hall_discussion_transaction.cjs');
exports.academyLearningHallDiscussion=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:12,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await runLearningHallDiscussion({db:getFirestore(),auth:request.auth,input:request.data||{}});
  }catch(error){
    const message=String(error?.message||'discussion_failed');
    const denied=/permission_denied|disabled_by_policy|admission_required|enrollment_required|prerequisite_not_completed/.test(message);
    throw new HttpsError(denied?'permission-denied':message==='revision_conflict'?'aborted':'failed-precondition',
      /^[a-z][a-z0-9_]+$/.test(message)?message:'discussion_failed');
  }
});
