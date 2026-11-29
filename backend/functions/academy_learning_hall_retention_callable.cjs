'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runRetentionService}=require('./academy_learning_hall_retention_service.cjs');
exports.academyLearningHallRetention=onCall({region:'us-central1',enforceAppCheck:true,
 maxInstances:2,timeoutSeconds:120,memory:'512MiB'},async request=>{
 try{
  if(!request.auth?.uid)throw Error('permission_denied');
  const identity=await getAuth().getUser(request.auth.uid);
  checkInstitutionSession(request.auth,identity);
  assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
  return await runRetentionService({db:getFirestore(),auth:request.auth,input:request.data});
 }catch(error){
  const msg=String(error?.message||'retention_failed');
  const denied=/permission_denied|identity_/.test(msg);
  throw new HttpsError(denied?'permission-denied':'failed-precondition',
   /^[a-z][a-z0-9_]+$/.test(msg)?msg:'retention_failed');
 }
});
