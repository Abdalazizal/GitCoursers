'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {defineSecret}=require('firebase-functions/params');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runLearningHallAssistant}=require('./academy_learning_hall_assistant_transaction.cjs');
const apiSecret=defineSecret('OPENAI_API_KEY');
exports.academyLearningHallAssistant=onCall({region:'us-central1',enforceAppCheck:true,
  secrets:[apiSecret],maxInstances:5,timeoutSeconds:40,memory:'512MiB'},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const identity=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,identity);
    assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
    if(!apiSecret.value()||!/^[-a-zA-Z0-9._]{2,80}$/.test(process.env.LEARNING_HALL_AI_MODEL||''))throw Error('assistant_provider_not_configured');
    return await runLearningHallAssistant({db:getFirestore(),auth:request.auth,
      input:request.data||{},apiKey:apiSecret.value(),model:process.env.LEARNING_HALL_AI_MODEL||'',revalidate:async()=>{const user=await getAuth().getUser(request.auth.uid);checkInstitutionSession(request.auth,user);assertTrustedIdentity(user,request.auth,request.data?.institutionId);}});
  }catch(error){
    const message=String(error?.message||'assistant_failed');
    const denied=/permission_denied|disabled_by_policy|admission_required|prerequisite_not_completed/.test(message);
    throw new HttpsError(denied?'permission-denied':['assistant_daily_limit','assistant_institution_daily_limit'].includes(message)?'resource-exhausted':'failed-precondition',
      /^[a-z][a-z0-9_]+$/.test(message)?message:'assistant_failed');
  }
});
