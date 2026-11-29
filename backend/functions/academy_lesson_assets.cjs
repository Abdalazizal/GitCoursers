'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {prepareAsset,finalizeAsset,reviewAsset}=
  require('./academy_lesson_assets_transaction.cjs');
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10};
const db=getFirestore();
function error(e) {
  const code=String(e.message||e);
  if(['permission_denied','unauthenticated_or_wrong_institution',
       'separation_of_duties'].includes(code))
    throw new HttpsError('permission-denied',code);
  if(code==='revision_conflict')throw new HttpsError('aborted',code);
  throw new HttpsError('failed-precondition',code);
}
exports.academyAssetPrepare=onCall(OPTIONS,async request=>{
  try {await requireInstitutionSession(request.auth);return await prepareAsset({db,input:request.data||{},auth:request.auth,
    serverTimestamp:()=>FieldValue.serverTimestamp()});}
  catch(e){error(e);}
});
exports.academyAssetFinalize=onCall(OPTIONS,async request=>{
  try {await requireInstitutionSession(request.auth);return await finalizeAsset({db,storage:getStorage(),
    input:request.data||{},auth:request.auth,
    serverTimestamp:()=>FieldValue.serverTimestamp()});}
  catch(e){error(e);}
});
exports.academyAssetReview=onCall(OPTIONS,async request=>{
  try {await requireInstitutionSession(request.auth);return await reviewAsset({db,input:request.data||{},auth:request.auth,
    serverTimestamp:()=>FieldValue.serverTimestamp()});}
  catch(e){error(e);}
});
