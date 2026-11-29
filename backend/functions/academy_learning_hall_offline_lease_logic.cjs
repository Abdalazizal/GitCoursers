'use strict';
const {createHash, timingSafeEqual}=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const SHA=/^[a-f0-9]{64}$/;
const MAX_LEASE_SECONDS=86400;
function validId(v){if(typeof v!=='string'||!ID.test(v))throw Error('invalid_lease_identifier');return v;}
function validDigest(v){if(typeof v!=='string'||!SHA.test(v))throw Error('invalid_asset_digest');return v;}
function validateIssue(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['institutionId','cohortId','lessonId','assetId','assetSha256','requestedSeconds'].includes(k)))throw Error('invalid_offline_lease_request');
  for(const key of ['institutionId','cohortId','lessonId','assetId'])validId(input[key]);
  validDigest(input.assetSha256);
  if(!Number.isSafeInteger(input.requestedSeconds)||input.requestedSeconds<60||input.requestedSeconds>MAX_LEASE_SECONDS)throw Error('invalid_offline_lease_duration');
  return input;
}
function fingerprint({uid,institutionId,cohortId,lessonId,assetId,assetSha256,enrollmentRecordId,epoch}){
  for(const x of [uid,institutionId,cohortId,lessonId,assetId])validId(x);
  validDigest(assetSha256);validId(enrollmentRecordId);
  if(!Number.isSafeInteger(epoch)||epoch<0)throw Error('invalid_lease_epoch');
  return createHash('sha256').update(JSON.stringify([uid,institutionId,cohortId,lessonId,assetId,assetSha256,enrollmentRecordId,epoch])).digest('hex');
}
function checkLease(lease,context,nowMs){
  if(!lease||typeof lease!=='object'||!Number.isSafeInteger(nowMs)||nowMs<0)return {allowed:false,reason:'invalid_lease'};
  if(!Number.isSafeInteger(lease.issuedAtMs)||!Number.isSafeInteger(lease.expiresAtMs)||lease.expiresAtMs<=lease.issuedAtMs||lease.expiresAtMs-lease.issuedAtMs>MAX_LEASE_SECONDS*1000)return {allowed:false,reason:'invalid_lease'};
  if(nowMs>=lease.expiresAtMs)return {allowed:false,reason:'expired'};
  if(context?.activeEnrollment!==true||context?.published!==true||context?.offlineEnabled!==true)return {allowed:false,reason:'access_revoked'};
  if(!Number.isSafeInteger(context.epoch)||context.epoch<0)return {allowed:false,reason:'invalid_epoch'};
  let expected;
  try{expected=fingerprint(context);}catch{return {allowed:false,reason:'invalid_context'};}
  if(typeof lease.fingerprint!=='string'||!SHA.test(lease.fingerprint))return {allowed:false,reason:'invalid_fingerprint'};
  const a=Buffer.from(expected,'hex'),b=Buffer.from(lease.fingerprint,'hex');
  if(!timingSafeEqual(a,b))return {allowed:false,reason:'revoked_or_changed'};
  return {allowed:true,reason:'valid'};
}
module.exports={MAX_LEASE_SECONDS,validateIssue,fingerprint,checkLease};
