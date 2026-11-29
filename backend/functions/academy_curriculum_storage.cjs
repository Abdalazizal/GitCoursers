'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const Transaction=require('./academy_curriculum_storage_transaction.cjs');
exports.academyCurriculumStorage=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:6,timeoutSeconds:120,memory:'1GiB'},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await Transaction.run({db:getFirestore(),bucket:getStorage().bucket(),auth:request.auth,
      input:request.data||{},serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(e){const message=String(e.message||e);
    throw new HttpsError(message==='revision_conflict'?'aborted':
      message==='permission_denied'?'permission-denied':
      /sync_upload_(?:quota|expired)/.test(message)?'resource-exhausted':'failed-precondition',message);
  }
});
