'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const Transaction=require('./academy_curriculum_workspace_transaction.cjs');
exports.academyCurriculumWorkspace=onCall({region:'us-central1',enforceAppCheck:true,
  timeoutSeconds:60,maxInstances:10},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await Transaction.run({db:getFirestore(),auth:request.auth,input:request.data||{},
      serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(e){const message=String(e.message||e);
    throw new HttpsError(message==='revision_conflict'?'aborted':
      /permission_denied|unauthenticated/.test(message)?'permission-denied':'failed-precondition',message);
  }
});
