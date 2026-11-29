'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const Ocr=require('./academy_curriculum_ocr_logic.cjs');
async function metadataToken(){
  const r=await fetch('http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token',
    {headers:{'Metadata-Flavor':'Google'},signal:AbortSignal.timeout(5000)});
  if(!r.ok)throw Error('ocr_credentials_unavailable');
  return (await r.json()).access_token;
}
exports.academyCurriculumOcr=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:4,timeoutSeconds:110,memory:'1GiB'},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    if(!['admin','teacher'].includes(request.auth.token.role))throw Error('permission_denied');
    const file=Ocr.readFile(request.data||{});
    if(!process.env.CURRICULUM_OCR_PROCESSOR_ID)throw Error('ocr_service_not_configured');
    const day=new Date().toISOString().slice(0,10),inst=request.data.institutionId;
    const quota=getFirestore().collection('institutions').doc(inst)
      .collection('academy_curriculum_ocr_quota').doc(`${request.auth.uid}_${day}`);
    // Consume quota before external service to bound spend even on rejected requests.
    await getFirestore().runTransaction(async tx=>{
      const old=await tx.get(quota),count=old.exists?(old.data().count||0):0;
      if(count>=20)throw Error('ocr_daily_quota_exceeded');
      tx.set(quota,{ownerUid:request.auth.uid,day,count:count+1,updatedAt:FieldValue.serverTimestamp()});
    });
    const ocr=await Ocr.requestDocumentAi(file,{
      project:process.env.CURRICULUM_OCR_PROJECT_ID||process.env.GCLOUD_PROJECT,
      location:process.env.CURRICULUM_OCR_LOCATION||'eu',
      processor:process.env.CURRICULUM_OCR_PROCESSOR_ID,tokenProvider:metadataToken});
    return {...ocr,sourceSha256:file.sha256,provider:'google_cloud_document_ai',
      workspaceOnly:true,neverAutoPublish:true};
  }catch(e){const message=String(e.message||e);
    throw new HttpsError(message==='permission_denied'?'permission-denied':'failed-precondition',message);
  }
});
