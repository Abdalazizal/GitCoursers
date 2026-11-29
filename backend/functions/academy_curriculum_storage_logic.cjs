'use strict';
const crypto=require('node:crypto');
const Workspace=require('./academy_curriculum_workspace_logic.cjs');
const MAX_SNAPSHOT=32*1024*1024;
const MAX_ASSET=48*1024*1024;
const UPLOAD_TTL_MS=60*60*1000;
const HASH=/^[a-f0-9]{64}$/;
const ID=/^[A-Za-z0-9_-]{12,80}$/;
const TYPES={
  'application/pdf':['%PDF-'],
  'image/png':[Buffer.from([137,80,78,71,13,10,26,10])],
  'image/jpeg':[Buffer.from([255,216,255])],
  'image/webp':['RIFF'],
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document':['PK\x03\x04'],
  'audio/mpeg':['ID3',Buffer.from([255,251]),Buffer.from([255,243]),Buffer.from([255,242])],
  'video/mp4':[],
};
function sha(data){return crypto.createHash('sha256').update(data).digest('hex');}
function validHash(hash){return typeof hash==='string'&&HASH.test(hash);}
function validateReservation(input){
  const kind=input.kind;
  if(kind!=='snapshot'&&kind!=='asset')throw Error('sync_invalid_kind');
  const max=kind==='snapshot'?MAX_SNAPSHOT:MAX_ASSET;
  if(!Number.isSafeInteger(input.sizeBytes)||input.sizeBytes<12||input.sizeBytes>max||
     !validHash(input.sha256))throw Error('sync_invalid_size_or_hash');
  if(kind==='snapshot'&&input.mimeType!=='application/json'||
     kind==='asset'&&!Object.hasOwn(TYPES,input.mimeType))throw Error('sync_invalid_mime');
  if(kind==='snapshot'&&(!Number.isSafeInteger(input.expectedRevision)||
      input.expectedRevision<0||input.expectedRevision>1000000))throw Error('revision_conflict');
  if(kind==='asset'&&(typeof input.fileName!=='string'||!input.fileName.trim()||
      input.fileName.length>160||/[\u0000-\u001f]/.test(input.fileName)))throw Error('sync_invalid_filename');
  return {kind,max};
}
function validateMediaBytes(data,mime){
  if(!Buffer.isBuffer(data)||!Object.hasOwn(TYPES,mime)||data.length<12)throw Error('sync_asset_invalid_content');
  const signs=TYPES[mime];
  if(signs.length&&!signs.some(x=>data.subarray(0,Buffer.byteLength(x)).equals(Buffer.from(x,'binary'))))
    throw Error('sync_asset_invalid_content');
  if(mime==='image/webp'&&data.toString('ascii',8,12)!=='WEBP')throw Error('sync_asset_invalid_content');
  if(mime==='video/mp4'&&data.toString('ascii',4,8)!=='ftyp')throw Error('sync_asset_invalid_content');
  if(mime==='application/pdf'&&/\/Encrypt\b/.test(data.toString('latin1')))throw Error('sync_asset_encrypted_pdf');
  return true;
}
function verifyObject({metadata,data,reservation}){
  if(!Buffer.isBuffer(data)||data.length!==reservation.sizeBytes||sha(data)!==reservation.sha256)
    throw Error('sync_uploaded_data_mismatch');
  if(!metadata||Number(metadata.size)!==reservation.sizeBytes||
    metadata.contentType!==reservation.mimeType||
    metadata.metadata?.ownerUid!==reservation.ownerUid||
    metadata.metadata?.sha256!==reservation.sha256)
    throw Error('sync_uploaded_metadata_mismatch');
  if(reservation.kind==='snapshot'){
    let bundle;try{bundle=JSON.parse(data.toString('utf8'));}catch(_){throw Error('sync_invalid_json');}
    Workspace.validateBundle(bundle,{maxBytes:MAX_SNAPSHOT});
    return {bundleSha:sha(data),nodeCount:bundle.nodes.length,linkCount:bundle.links.length,
      assets:[...new Map(bundle.nodes.flatMap(n=>n.syncAssets||[]).map(a=>[a.assetId,a])).values()]};
  }
  validateMediaBytes(data,reservation.mimeType);
  return {bundleSha:sha(data)};
}
function basePath(inst,uid){return `academy_curriculum_sync/${inst}/${uid}`;}
function pathFor(inst,uid,kind,transferId){
  if(!ID.test(transferId)||!Workspace.ID.test(uid))throw Error('sync_invalid_transfer_id');
  return `${basePath(inst,uid)}/${kind==='snapshot'?'snapshots':'assets'}/${transferId}`;
}
function epoch(value){return typeof value?.toMillis==='function'?value.toMillis():new Date(value).getTime();}
function assertOwner(row,uid,inst){
  if(!row||row.ownerUid!==uid||row.institutionId!==inst)throw Error('permission_denied');
}
function currentRevision(head,legacy){return head?.revision??legacy?.revision??0;}
function descriptor(row){
  if(!row)return {revision:0,empty:true,workspaceOnly:true};
  if(row.mode==='legacy')return {revision:row.revision,legacy:true,bundle:row.bundle,digest:row.digest,workspaceOnly:true};
  return {revision:row.revision,storagePath:row.objectPath,sha256:row.sha256,sizeBytes:row.sizeBytes,
    workspaceOnly:true,mode:'storage'};
}
module.exports={MAX_SNAPSHOT,MAX_ASSET,UPLOAD_TTL_MS,HASH,ID,TYPES,sha,validHash,
  validateReservation,validateMediaBytes,verifyObject,basePath,pathFor,assertOwner,
  currentRevision,descriptor,epoch};
