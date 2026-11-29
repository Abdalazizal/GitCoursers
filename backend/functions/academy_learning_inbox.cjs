'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runLearningInbox}=require('./academy_learning_inbox_transaction.cjs');
exports.academyLearningInbox=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw new Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await runLearningInbox({db:getFirestore(),auth:request.auth,
      input:request.data||{},serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(error){
    const message=String(error?.message||'learning_inbox_failed');
    if(message==='permission_denied')throw new HttpsError('permission-denied',message);
    if(message==='revision_conflict')throw new HttpsError('aborted',message);
    throw new HttpsError('failed-precondition',
      /^[a-z][a-z_]+$/.test(message)?message:'learning_inbox_failed');
  }
});
