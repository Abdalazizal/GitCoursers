'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runCohortAnalytics}=require('./academy_learning_hall_cohort_analytics_transaction.cjs');
exports.academyLearningHallCohortAnalytics=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:60},async request=>{
 try{
  if(!request.auth?.uid)throw Error('permission_denied');
  const identity=await getAuth().getUser(request.auth.uid);
  checkInstitutionSession(request.auth,identity);
  assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
  return await runCohortAnalytics({db:getFirestore(),auth:request.auth,input:request.data});
 }catch(error){
  const msg=String(error?.message||'analytics_failed');
  const denied=/permission_denied|identity_|not_published/.test(msg);
  throw new HttpsError(denied?'permission-denied':'failed-precondition',
   /^[a-z][a-z0-9_]+$/.test(msg)?msg:'analytics_failed');
 }
});
