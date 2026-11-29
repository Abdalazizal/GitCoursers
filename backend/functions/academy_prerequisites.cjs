'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_prerequisite_transaction.cjs');
exports.academyPrerequisites=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await T.run({db:getFirestore(),input:request.data||{},auth:request.auth,
      serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(e){
    const message=String(e?.message||'prerequisite_request_failed');
    const code=['permission_denied','separation_of_duties','department_permission_denied']
      .includes(message)?'permission-denied':message==='revision_conflict'?'aborted':'failed-precondition';
    throw new HttpsError(code,/^[a-z][a-z0-9_]+$/.test(message)?message:
      'prerequisite_request_failed');
  }
});
