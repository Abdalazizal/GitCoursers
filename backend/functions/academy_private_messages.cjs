'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runPrivateMessages}=require('./academy_private_messages_service.cjs');

exports.academyPrivateMessages=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:12,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    const lookup=async q=>{try{return q.uid?await getAuth().getUser(q.uid):await getAuth().getUserByEmail(q.email);}
      catch(e){if(e?.code==='auth/user-not-found')throw Error('message_recipient_unavailable');throw e;}};
    return await runPrivateMessages({db:getFirestore(),auth:request.auth,input:request.data||{},sender:user,lookup});
  }catch(error){
    const message=String(error?.message||'messages_failed');
    const denied=/permission_denied|students_not_allowed|recipient_unavailable/.test(message);
    throw new HttpsError(denied?'permission-denied':message==='message_rate_limited'?'resource-exhausted':'failed-precondition',
      /^[a-z][a-z0-9_]+$/.test(message)?message:'messages_failed');
  }
});
