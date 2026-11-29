'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const Transaction=require('./academy_curriculum_import_transaction.cjs');
exports.academyCurriculumImport=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:90},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await Transaction.run({db:getFirestore(),auth:request.auth,
    input:request.data||{},serverTimestamp:()=>FieldValue.serverTimestamp()});}
  catch(error){
    const msg=String(error.message||error);
    const code=/permission_denied|separation_of_duties|unauthenticated_or_wrong_institution/.test(msg)
      ?'permission-denied':msg==='revision_conflict'?'aborted':'failed-precondition';
    throw new HttpsError(code,msg);
  }
});
