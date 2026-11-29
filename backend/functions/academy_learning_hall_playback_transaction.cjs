'use strict';
// Private, unverified playback bookmarks. Never authoritative for grades or attendance.
const {mergeCheckpoint,checkpoint}=require('./academy_learning_hall_playback_sync_logic.cjs');
const Journal=require('./academy_learning_hall_journal_transaction.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const {createHash}=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const HASH=/^[a-f0-9]{64}$/;
function validate(input){
 if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>2000)throw Error('invalid_playback_request');
 const allowed=['institutionId','cohortId','lessonId','assetSha256','action','checkpoint'];
 if(Object.keys(input).some(k=>!allowed.includes(k))||!['read','save'].includes(input.action)||
  ![input.institutionId,input.cohortId,input.lessonId].every(x=>typeof x==='string'&&ID.test(x))||
  typeof input.assetSha256!=='string'||!HASH.test(input.assetSha256))throw Error('invalid_playback_request');
 if(input.action==='read'&&input.checkpoint!==undefined||input.action==='save'&&!input.checkpoint)throw Error('invalid_playback_request');
 if(input.action==='save'){
  const point=checkpoint(input.checkpoint);
  if(point.lessonId!==input.lessonId||point.assetSha256!==input.assetSha256)throw Error('playback_identity_mismatch');
 }
 return input;
}
function documentId(uid,input){return 'pb_'+createHash('sha256').update([uid,input.cohortId,input.lessonId,input.assetSha256].join('|')).digest('hex').slice(0,48);}
async function runPlayback({db,auth,input,now=()=>Date.now(),authorize=Journal.authorized}){
 const r=validate(input);L.member(auth,r.institutionId,['student']);
 const ctx=T.context(db,r.institutionId);
 return db.runTransaction(async tx=>{
  const {proof,sourceVersion,policy}=await authorize(tx,ctx,auth,r.lessonId,r.cohortId);
  if(!proof?.enrollmentRecordId||!sourceVersion)throw Error('learning_hall_access_proof_invalid');
  if(policy?.settings?.mediaEnabled===false)throw Error('learning_hall_media_disabled_by_policy');
  const ref=ctx.root.collection('academy_learning_hall_playback_private').doc(documentId(auth.uid,r));
  const snap=await tx.get(ref);const stored=snap.exists?snap.data():null;
  if(stored&&(stored.ownerUid!==auth.uid||stored.cohortId!==r.cohortId||stored.sourceVersion!==sourceVersion||
   stored.enrollmentRecordId!==proof.enrollmentRecordId||stored.scope!=='unverified_private_playback'))
   throw Error('playback_source_or_enrollment_changed');
  if(r.action==='read')return {checkpoint:stored?checkpoint(stored.checkpoint):null,scope:'unverified_private_playback'};
  const timestamp=now();
  const next=mergeCheckpoint(stored?.checkpoint||null,r.checkpoint,{authenticatedStudentId:auth.uid,
   expectedAssetSha256:r.assetSha256,serverNowMs:timestamp});
  if(next.conflict)return {checkpoint:checkpoint(stored.checkpoint),conflict:true,scope:'unverified_private_playback'};
  tx.set(ref,{ownerUid:auth.uid,cohortId:r.cohortId,lessonId:r.lessonId,
   assetSha256:r.assetSha256,sourceVersion,enrollmentRecordId:proof.enrollmentRecordId,
   scope:'unverified_private_playback',checkpoint:next});
  return {checkpoint:next,conflict:false,scope:'unverified_private_playback'};
 });
}
module.exports={validate,documentId,runPlayback};
