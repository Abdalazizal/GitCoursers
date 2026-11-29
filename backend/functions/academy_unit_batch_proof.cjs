'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runUnitBatchProof}=require('./academy_unit_batch_proof_transaction.cjs');
exports.academyUnitBatchProof=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await runUnitBatchProof({db:getFirestore(),auth:request.auth,
      input:request.data||{},serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(err){
    const msg=String(err?.message||'unit_proof_failed');
    throw new HttpsError(['permission_denied','unauthenticated_or_wrong_institution'].includes(msg)?
      'permission-denied':msg==='revision_conflict'?'aborted':'failed-precondition',
      /^[a-z][a-z_]+$/.test(msg)?msg:'unit_proof_failed');
  }
});
