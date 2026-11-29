'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const Logic=require('./academy_curriculum_ocr_batch_logic.cjs');
async function metadataToken(){
  const r=await fetch('http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token',
    {headers:{'Metadata-Flavor':'Google'},signal:AbortSignal.timeout(5000)});
  if(!r.ok)throw Error('ocr_credentials_unavailable');
  return (await r.json()).access_token;
}
exports.academyCurriculumOcrBatch=onCall({region:'us-central1',enforceAppCheck:true,
  timeoutSeconds:120,maxInstances:4,memory:'1GiB'},async request=>{
  try{
    const inst=request.data?.institutionId,uid=request.auth?.uid,action=request.data?.action;
    if(!uid)throw Error('permission_denied');
    const user=await getAuth().getUser(uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,inst);
    if(!['teacher','admin'].includes(request.auth.token.role))throw Error('permission_denied');
    if(!['start','poll','purge'].includes(action))throw Error('ocr_batch_invalid_action');
    const db=getFirestore(),bucket=getStorage().bucket(),root=db.collection('institutions').doc(inst);
    const jobs=root.collection('academy_curriculum_ocr_batch_jobs');
    const config={project:process.env.CURRICULUM_OCR_PROJECT_ID||process.env.GCLOUD_PROJECT,
      location:process.env.CURRICULUM_OCR_LOCATION||'eu',
      processor:process.env.CURRICULUM_OCR_PROCESSOR_ID,bucket:bucket.name};
    Logic.configuration(config);
    if(action==='start'){
      if(request.data.consent!==true)throw Error('ocr_consent_required');
      const assetId=request.data.assetId;
      if(typeof assetId!=='string'||!/^[A-Za-z0-9_-]{12,80}$/.test(assetId))throw Error('ocr_invalid_asset');
      const assetSnap=await root.collection('academy_curriculum_storage_assets').doc(assetId).get();
      if(!assetSnap.exists)throw Error('ocr_invalid_asset');
      const asset=assetSnap.data();
      if(asset.ownerUid!==uid||asset.institutionId!==inst||asset.status!=='ready'||
        asset.mimeType!=='application/pdf'||asset.sizeBytes>48*1024*1024)
        throw Error('ocr_invalid_asset');
      const date=new Date().toISOString().slice(0,10);
      const quota=root.collection('academy_curriculum_ocr_quota').doc(`${uid}_batch_${date}`);
      await db.runTransaction(async tx=>{
        const old=await tx.get(quota),count=old.exists?(old.data().count||0):0;
        if(count>=6)throw Error('ocr_batch_daily_quota_exceeded');
        tx.set(quota,{ownerUid:uid,count:count+1,day:date,updatedAt:FieldValue.serverTimestamp()});
      });
      const id=Logic.newJobId();
      const outputPrefix=`academy_curriculum_ocr_output/${inst}/${uid}/${id}/`;
      const ref=jobs.doc(id);
      await ref.create({jobId:id,ownerUid:uid,institutionId:inst,status:'starting',
        inputAssetId:assetId,inputSha256:asset.sha256,outputPrefix,
        createdAt:FieldValue.serverTimestamp()});
      try{
        const name=await Logic.batchRequest({...config,inputPath:asset.objectPath,
          outputPrefix,token:await metadataToken()});
        await ref.update({status:'running',operationName:name,startedAt:FieldValue.serverTimestamp()});
      }catch(error){await ref.update({status:'failed',failureCode:String(error.message||error).slice(0,140)});throw error;}
      return {jobId:id,status:'running',requiresHumanReview:true};
    }
    const id=request.data.jobId;
    if(typeof id!=='string'||!/^ocrb_[A-Za-z0-9_-]{19}$/.test(id))throw Error('ocr_invalid_job_id');
    const ref=jobs.doc(id),snap=await ref.get();
    if(!snap.exists||snap.data().ownerUid!==uid||snap.data().institutionId!==inst)
      throw Error('permission_denied');
    const job=snap.data();
    if(action==='purge'){
      if(job.status==='purged')return {status:'purged'};
      await ref.update({status:'purged',purgedAt:FieldValue.serverTimestamp()});
      const [files]=await bucket.getFiles({prefix:job.outputPrefix,maxResults:101,autoPaginate:false});
      for(const file of files)await file.delete({ignoreNotFound:true});
      return {status:'purged'};
    }
    if(job.status==='purged')throw Error('ocr_batch_purged');
    if(job.status==='failed')return {status:'failed',failureCode:job.failureCode||'provider_failed'};
    if(job.status==='starting')return {status:'starting'};
    const status=await Logic.batchStatus({...config,operationName:job.operationName,
      token:await metadataToken()});
    if(!status.done)return {status:'running',jobId:id};
    if(status.error){await ref.update({status:'failed',failureCode:status.error});
      return {status:'failed',failureCode:status.error};}
    const [files]=await bucket.getFiles({prefix:job.outputPrefix,maxResults:101,autoPaginate:false});
    if(!files.length)return {status:'collecting',jobId:id};
    if(files.length>100)throw Error('ocr_batch_too_many_outputs');
    const parsed=[];
    for(const f of files){
      if(!f.name.endsWith('.json'))continue;
      const [buf]=await f.download();
      if(buf.length>16*1024*1024)throw Error('ocr_batch_output_too_large');
      parsed.push(JSON.parse(buf.toString('utf8')));
    }
    if(!parsed.length)return {status:'collecting',jobId:id};
    const out=Logic.mergeOutput(parsed);
    await ref.update({status:'complete',completedAt:FieldValue.serverTimestamp()});
    return {status:'complete',jobId:id,sourceSha256:job.inputSha256,
      ...out,workspaceOnly:true,neverAutoPublish:true};
  }catch(error){const message=String(error.message||error);
    throw new HttpsError(message==='permission_denied'?'permission-denied':'failed-precondition',message);
  }
});
