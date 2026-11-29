'use strict';
const InstitutionPolicy=require('./academy_institution_participation_policy.cjs');
// Private, institution-scoped formative rewards. No official grades or certificates.
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const SCOPE='private_formative_wallet_since_v6156';
const hash=(v)=>createHash('sha256').update(JSON.stringify(v)).digest('hex');
const integer=(n,min=0,max=Number.MAX_SAFE_INTEGER)=>Number.isSafeInteger(n)&&n>=min&&n<=max;
const validId=v=>typeof v==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(v)&&!/^__.*__$/.test(v);
function refs(root,uid){if(!validId(uid))throw Error('invalid_wallet_owner');const profile=root.collection('academy_participation_wallets').doc(hash(uid));return {profile,events:profile.collection('events')};}
function validateProfile(row,inst,uid){
 if(!row||row.institutionId!==inst||row.studentUid!==uid||!integer(row.points)||!integer(row.assignmentCount)||!integer(row.quizCount)||!integer(row.revision)||row.revision!==row.assignmentCount+row.quizCount||row.points>row.revision*100)throw Error('wallet_profile_integrity_failed');
 return row;
}
function empty(inst,uid){return {institutionId:inst,studentUid:uid,points:0,assignmentCount:0,quizCount:0,revision:0};}
function validateEvent(row,id,inst,uid){
 if(!row||row.institutionId!==inst||row.studentUid!==uid||!['assignment','quiz'].includes(row.kind)||!validId(row.activityId)||!validId(row.courseId)||!validId(row.lessonId)||!validId(row.evidenceId)||!integer(row.evidenceRevision,1)||!integer(row.points,0,100)||!integer(row.policyRevision)||!integer(row.walletRevision,1)||!integer(row.awardedAtMs,1)||(row.policySource!==undefined&&row.policySource!=='institution')||(row.origin!==undefined&&row.origin!=='verified_backfill')||id!==hash([row.kind,row.activityId]))throw Error('wallet_event_integrity_failed');
 return row;
}
// Call before ANY writes in the source transaction. A retry reads the same deterministic event.
async function prepareAward({tx,db,root,auth,kind,activityId,courseId,lessonId,evidenceId,evidenceRevision,now}){
 const uid=auth.uid,inst=root.id;L.member(auth,inst,['student']);
 if(!['assignment','quiz'].includes(kind)||![activityId,courseId,lessonId,evidenceId].every(validId)||!integer(evidenceRevision,1)||!integer(now,1))throw Error('invalid_wallet_award');
 const {profile,events}=refs(root,uid),event=events.doc(hash([kind,activityId]));
 const prior=await tx.get(event),head=await tx.get(profile);
 const before=head.exists?validateProfile(head.data(),inst,uid):empty(inst,uid);
 if(prior.exists){const existing=validateEvent(prior.data(),event.id,inst,uid);if(!head.exists||existing.walletRevision>before.revision||existing.points>before.points)throw Error('wallet_profile_integrity_failed');return null;}
 const policyState=await InstitutionPolicy.state(tx,db,root),policy=policyState.effective;
 const next={...before,points:before.points+policy.pointsPerActivity,assignmentCount:before.assignmentCount+(kind==='assignment'?1:0),quizCount:before.quizCount+(kind==='quiz'?1:0),revision:before.revision+1};
 validateProfile(next,inst,uid);
 const row={institutionId:inst,studentUid:uid,kind,activityId,courseId,lessonId,evidenceId,evidenceRevision,points:policy.pointsPerActivity,policyRevision:policy.revision,...(policyState.source==='institution'?{policySource:'institution'}:{}),walletRevision:next.revision,awardedAtMs:now};
 validateEvent(row,event.id,inst,uid);return {profile,event,next,row,exists:head.exists};
}
function commitAward(tx,award,stamp){if(!award)return;if(award.exists)tx.set(award.profile,{...award.next,updatedAt:stamp()});else tx.create(award.profile,{...award.next,updatedAt:stamp()});tx.create(award.event,{...award.row,createdAt:stamp()});}
function validateRequest(input){if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['institutionId','limit','beforeRevision'].includes(k)))throw Error('invalid_wallet_request');const limit=input.limit??20,beforeRevision=input.beforeRevision??null;if(!integer(limit,1,50)||(beforeRevision!==null&&!integer(beforeRevision,2)))throw Error('invalid_wallet_cursor');return {institutionId:L.identifier(input.institutionId,L.INST),limit,beforeRevision};}
async function readWallet({db,auth,input}){
 const {institutionId:inst,limit,beforeRevision}=validateRequest(input);L.member(auth,inst,['student']);const uid=auth.uid,root=db.collection('institutions').doc(inst),{profile,events}=refs(root,uid);
 return db.runTransaction(async tx=>{
 const head=await tx.get(profile),p=head.exists?validateProfile(head.data(),inst,uid):empty(inst,uid),policyState=await InstitutionPolicy.state(tx,db,root),policy=policyState.effective;
 if(beforeRevision!==null&&beforeRevision>p.revision)throw Error('invalid_wallet_cursor');
 let query=events.orderBy('walletRevision','desc');if(beforeRevision!==null)query=query.startAfter(beforeRevision);
 const result=await tx.get(query.limit(limit+1));const page=result.docs.slice(0,limit).map(d=>{const r=validateEvent(d.data(),d.id,inst,uid);return {kind:r.kind,activityId:r.activityId,courseId:r.courseId,lessonId:r.lessonId,points:r.points,policyRevision:r.policyRevision,...(r.policySource?{policySource:r.policySource}:{}),walletRevision:r.walletRevision,awardedAtMs:r.awardedAtMs,...(r.origin==='verified_backfill'?{origin:r.origin}:{})};});
 const expected=beforeRevision===null?p.revision:beforeRevision-1;
 if(result.size!==Math.min(limit+1,expected)||page.length!==Math.min(limit,expected)||page.some((r,i)=>r.walletRevision!==expected-i))throw Error('wallet_history_integrity_failed');
 const level=1+Math.floor(p.points/policy.pointsPerLevel);if(!integer(level,1))throw Error('wallet_profile_integrity_failed');
 return {scope:SCOPE,points:p.points,assignmentCount:p.assignmentCount,quizCount:p.quizCount,revision:p.revision,level,pointsToNext:policy.pointsPerLevel-p.points%policy.pointsPerLevel,pointsPerLevel:policy.pointsPerLevel,...(policyState.source==='institution'?{policySource:'institution'}:{}),events:page,nextBeforeRevision:result.size>limit?page.at(-1).walletRevision:null};
 });
}
module.exports={SCOPE,refs,validateProfile,validateEvent,prepareAward,commitAward,validateRequest,readWallet};
