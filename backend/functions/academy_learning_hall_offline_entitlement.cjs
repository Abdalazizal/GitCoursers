'use strict';
// Server-owned media catalogue and enrollment-gated offline entitlement.
// The caller never supplies the download URL, digest, or asset identity.
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Journal=require('./academy_learning_hall_journal_transaction.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const HASH=/^[a-f0-9]{64}$/;
const MAX_SECONDS=86400;
function validate(input){
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['institutionId','cohortId','lessonId','action','requestedSeconds'].includes(k))||
 ![input.institutionId,input.cohortId,input.lessonId].every(v=>typeof v==='string'&&ID.test(v))||
 !['issue','status'].includes(input.action)||
 (input.action==='issue'&&(!Number.isSafeInteger(input.requestedSeconds)||input.requestedSeconds<60||input.requestedSeconds>MAX_SECONDS))||
 (input.action==='status'&&input.requestedSeconds!==undefined))throw Error('invalid_offline_entitlement_request');
 return input;
}
function trustedAsset(asset,lessonId){
 if(!asset||asset.lessonId!==lessonId||asset.status!=='published'||asset.offlineEnabled!==true||
 typeof asset.assetId!=='string'||!ID.test(asset.assetId)||typeof asset.sha256!=='string'||!HASH.test(asset.sha256)||
 !Number.isSafeInteger(asset.sizeBytes)||asset.sizeBytes<=0||asset.sizeBytes>96*1024*1024||
 typeof asset.downloadUrl!=='string')throw Error('offline_asset_not_available');
 let url;try{url=new URL(asset.downloadUrl);}catch{throw Error('offline_asset_not_available');}
 if(url.protocol!=='https:'||!url.hostname||url.username||url.password||url.hash||
 /^(localhost|127\.|10\.|192\.168\.|169\.254\.|0\.|::1$)/i.test(url.hostname))throw Error('offline_asset_not_available');
 return {assetId:asset.assetId,sha256:asset.sha256,sizeBytes:asset.sizeBytes,downloadUrl:url.toString()};
}
function recordId(uid,cohortId,lessonId){return 'ol_'+createHash('sha256').update(JSON.stringify([uid,cohortId,lessonId])).digest('hex').slice(0,48);}
async function runEntitlement({db,auth,input,now=()=>Date.now(),authorize=Journal.authorized}){
 const r=validate(input);L.member(auth,r.institutionId,['student']);
 const ctx=T.context(db,r.institutionId);
 return db.runTransaction(async tx=>{
  const {proof,sourceVersion,policy}=await authorize(tx,ctx,auth,r.lessonId,r.cohortId);
  if(!proof?.enrollmentRecordId||!sourceVersion)throw Error('learning_hall_access_proof_invalid');
  if(policy?.settings?.mediaEnabled===false||policy?.settings?.offlineEnabled===false)throw Error('offline_disabled_by_policy');
  const assetRef=ctx.root.collection('academy_learning_hall_offline_assets').doc(r.lessonId);
  const assetSnap=await tx.get(assetRef);
  const asset=trustedAsset(assetSnap.exists?assetSnap.data():null,r.lessonId);
  const leaseRef=ctx.root.collection('academy_learning_hall_offline_leases').doc(recordId(auth.uid,r.cohortId,r.lessonId));
  const previousSnap=await tx.get(leaseRef);
  const previous=previousSnap.exists?previousSnap.data():null;
  const current=now();if(!Number.isSafeInteger(current)||current<0)throw Error('invalid_server_clock');
  const match=previous?.ownerUid===auth.uid&&previous?.enrollmentRecordId===proof.enrollmentRecordId&&
   previous?.sourceVersion===sourceVersion&&previous?.assetSha256===asset.sha256&&previous?.assetId===asset.assetId;
  if(r.action==='status')return {active:!!match&&previous.expiresAtMs>current,expiresAtMs:match?previous.expiresAtMs:null,serverNowMs:current};
  const expiresAtMs=current+r.requestedSeconds*1000;
  const lease={ownerUid:auth.uid,institutionId:r.institutionId,cohortId:r.cohortId,lessonId:r.lessonId,
   enrollmentRecordId:proof.enrollmentRecordId,sourceVersion,assetId:asset.assetId,assetSha256:asset.sha256,
   sizeBytes:asset.sizeBytes,issuedAtMs:current,expiresAtMs,scope:'private_offline_cache_not_drm'};
  tx.set(leaseRef,lease);
  return {assetId:asset.assetId,assetSha256:asset.sha256,sizeBytes:asset.sizeBytes,
   downloadUrl:asset.downloadUrl,sourceVersion,expiresAtMs,serverNowMs:current,scope:lease.scope};
 });
}
module.exports={validate,trustedAsset,recordId,runEntitlement};
