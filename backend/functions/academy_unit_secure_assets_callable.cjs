'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {studentAssets}=require('./academy_unit_secure_assets.cjs');
exports.academyStudentUnitAssets=onCall({region:'us-central1',enforceAppCheck:true,
  timeoutSeconds:60,maxInstances:10},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    return await studentAssets({db:getFirestore(),storage:getStorage(),
      input:request.data||{},auth:request.auth});
  }catch(err){
    const message=String(err?.message||'asset_access_failed');
    throw new HttpsError(message==='permission_denied'?'permission-denied':'failed-precondition',
      /^[a-z][a-z_]+$/.test(message)?message:'asset_access_failed');
  }
});
