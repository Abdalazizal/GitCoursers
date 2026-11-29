'use strict';
const crypto=require('node:crypto');
const {assertActor}=require('./academy_workflow_logic.cjs');
const ASSET=/^a_[A-Za-z0-9_-]{22}$/;
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const INST=/^[A-Za-z0-9_-]{3,80}$/;
const HASH=/^[a-f0-9]{64}$/;
const MAX_BYTES=8*1024*1024;
const MIME_EXT={
  'application/pdf':['pdf'],
  'image/png':['png'],
  'image/jpeg':['jpg','jpeg'],
  'audio/mpeg':['mp3'],
  'video/mp4':['mp4'],
};
function validateRequest(input) {
  if(!input||!INST.test(input.institutionId||'')||
      !ID.test(input.lessonId||'')||!ASSET.test(input.assetId||'')||
      typeof input.filename!=='string'||input.filename.length>100||
      !/^[^\x00-\x1f\\/]+\.[A-Za-z0-9]{2,5}$/.test(input.filename)||
      input.filename.includes('..')||!Object.hasOwn(MIME_EXT,input.mimeType)||
      !MIME_EXT[input.mimeType].includes(input.filename.split('.').at(-1).toLowerCase())||
      !Number.isSafeInteger(input.sizeBytes)||input.sizeBytes<12||
      input.sizeBytes>MAX_BYTES||!HASH.test(input.sha256||''))
    throw new Error('invalid_asset_payload');
  return {institutionId:input.institutionId,lessonId:input.lessonId,
    recordId:input.assetId,filename:input.filename.trim(),
    mimeType:input.mimeType,sizeBytes:input.sizeBytes,sha256:input.sha256};
}
function storagePath(row) {
  if(!row||!INST.test(row.institutionId||'')||!ID.test(row.lessonId||'')||
      !ASSET.test(row.recordId||''))throw new Error('invalid_asset_identifier');
  return `academy_lesson_assets/${row.institutionId}/${row.lessonId}/${row.recordId}`;
}
function signature(bytes) {
  if(!bytes||bytes.length<12||bytes.length>MAX_BYTES)return null;
  const prefix=signatureBytes=>signatureBytes.every((v,i)=>bytes[i]===v);
  if(prefix([0x25,0x50,0x44,0x46,0x2d])&&
      bytes.subarray(Math.max(0,bytes.length-1024)).toString('latin1').includes('%%EOF'))
    return 'application/pdf';
  if(prefix([137,80,78,71,13,10,26,10])&&
      bytes.subarray(12,16).toString('ascii')==='IHDR')return 'image/png';
  if(prefix([255,216,255])&&bytes.at(-2)===255&&bytes.at(-1)===217)return 'image/jpeg';
  if(prefix([73,68,51])||(bytes[0]===255&&(bytes[1]&224)===224))return 'audio/mpeg';
  if(bytes.subarray(4,8).toString('ascii')==='ftyp')return 'video/mp4';
  return null;
}
function verifyUploaded(row,metadata,bytes) {
  if(!metadata||!bytes||metadata.contentType!==row.mimeType||
      Number(metadata.size)!==row.sizeBytes||bytes.length!==row.sizeBytes||
      metadata.metadata?.ownerUid!==row.ownerUid||
      metadata.metadata?.sha256!==row.sha256||
      signature(bytes)!==row.mimeType||
      crypto.createHash('sha256').update(bytes).digest('hex')!==row.sha256)
    throw new Error('asset_integrity_failed');
}
function actor(auth,institutionId,operation) {
  return assertActor(auth,institutionId,operation==='review'?'review':'edit');
}
function decision(auth,row,input) {
  if(!row||!['approve','reject','revoke'].includes(input.action)||
      input.institutionId!==row.institutionId||input.assetId!==row.recordId)
    throw new Error('invalid_asset_decision');
  const reviewer=actor(auth,row.institutionId,'review');
  if(!Number.isSafeInteger(input.expectedRevision)||
      input.expectedRevision!==row.revision)throw new Error('revision_conflict');
  if(input.action==='revoke'?row.status!=='published':row.status!=='submitted')
    throw new Error('invalid_asset_transition');
  if(input.action==='approve'&&reviewer===row.ownerUid)
    throw new Error('separation_of_duties');
  const reason=input.reason??'';
  if(typeof reason!=='string'||reason.length>300||
      (input.action!=='approve'&&reason.trim().length<10))
    throw new Error('asset_reason_required');
  return {...row,status:input.action==='approve'?'published':
    input.action==='reject'?'rejected':'revoked',revision:row.revision+1,
    reviewerUid:reviewer,reviewReason:reason.trim()};
}
module.exports={validateRequest,storagePath,signature,verifyUploaded,
  actor,decision,MAX_BYTES,MIME_EXT};
