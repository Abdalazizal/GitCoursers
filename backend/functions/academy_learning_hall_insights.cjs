'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runInsights}=require('./academy_learning_hall_insights_transaction.cjs');
exports.academyLearningHallInsights=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:6,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await runInsights({db:getFirestore(),auth:request.auth,input:request.data||{}});
  }catch(error){
    const message=String(error?.message||'insights_failed');
    throw new HttpsError(/permission_denied/.test(message)?'permission-denied':'failed-precondition',
      /^[a-z][a-z0-9_]+$/.test(message)?message:'insights_failed');
  }
});
