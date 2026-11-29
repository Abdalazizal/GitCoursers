'use strict';
// Durable private snapshots of formative badges earned from audited wallets.
const {createHash}=require('node:crypto');
const {canonical}=require('./academy_prerequisite_receipt.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const W=require('./academy_participation_wallet.cjs');
const A=require('./academy_wallet_verified_balance.cjs');
const C=require('./academy_recognition_catalog.cjs');
const digest=v=>createHash('sha256').update(JSON.stringify(canonical(v))).digest('hex');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const SCOPE='private_permanent_formative_badges';
const validHash=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const exact=(v,keys)=>v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
function identity(b){const conditions=[{metric:b.metric,minimum:b.minimum},...(b.additional||[])].sort((a,b)=>a.metric.localeCompare(b.metric));return digest({name:b.name,conditions,mode:b.conditionMode||'all'});}
function checked(row,id,inst,uid){
 if(!row||row.institutionId!==inst||row.studentUid!==uid||row.awardId!==id||!validHash(id)||!Number.isSafeInteger(row.catalogRevision)||row.catalogRevision<0||!Number.isSafeInteger(row.earnedAtMs)||row.earnedAtMs<1||!validHash(row.walletDigest))throw Error('invalid_recognition_award_integrity');
 const {receiptDigest,...data}=row;
 if(receiptDigest!==digest(data))throw Error('invalid_recognition_award_integrity');
 const badge=C.validate({...C.defaults(),badges:[row.badge]}).badges[0];
 if(identity(badge)!==id||!badge.enabled||!C.evaluate(row.metrics,{...C.defaults(),badges:[badge]}).badges[0].earned)throw Error('invalid_recognition_award_integrity');
 return row;
}
function revocations(root,uid){return W.refs(root,uid).profile.collection('award_revocations');}
async function revocation(tx,root,uid,row){const snap=await tx.get(revocations(root,uid).doc(row.awardId));if(!snap.exists)return null;const r=snap.data(),{digest:hash,...body}=r;if(r.institutionId!==root.id||r.studentUid!==uid||r.awardId!==row.awardId||r.awardDigest!==row.receiptDigest||!Number.isSafeInteger(r.revokedAtMs)||r.revokedAtMs<row.earnedAtMs||typeof r.actor!=='string'||typeof r.reason!=='string'||hash!==digest(body))throw Error('invalid_recognition_award_revocation_integrity');return r;}
function view(row,rev,admin=false){return {awardId:row.awardId,badge:row.badge,catalogRevision:row.catalogRevision,earnedAtMs:row.earnedAtMs,metrics:row.metrics,status:rev?'revoked':'active',...(rev?{revokedAtMs:rev.revokedAtMs,reason:rev.reason}:{}),...(admin?{awardDigest:row.receiptDigest,...(rev?{revokedBy:rev.actor}:{})}:{})};}
async function claim({db,auth,input,now=Date.now(),timestamp}){
 if(!exact(input,['institutionId','catalogRevision'])||!Number.isSafeInteger(input.catalogRevision)||input.catalogRevision<0||!Number.isSafeInteger(now)||now<1)throw Error('invalid_recognition_award_request');
 const inst=L.identifier(input.institutionId,L.INST);L.member(auth,inst,['student']);const root=db.collection('institutions').doc(inst),uid=auth.uid,col=W.refs(root,uid).profile.collection('awards');
 return db.runTransaction(async tx=>{
  const snap=await tx.get(root.collection('academy_recognition_config').doc('catalog'));
  const catalog=snap.exists?C.validate(Object.fromEntries(['revision','boardEnabled','levels','badges'].map(k=>[k,snap.data()[k]]))):C.defaults();
  if(catalog.revision!==input.catalogRevision)throw Error('invalid_recognition_award_conflict');
  const {report}=await A.inspect({tx,root,uid,now});if(!report.matches)throw Error('invalid_recognition_wallet');
  const metrics=report.computed,earned=C.evaluate(metrics,catalog).badges.filter(b=>b.earned),pending=[];let already=0,revoked=0;
  for(const item of earned){const badge=catalog.badges.find(b=>b.name===item.name),awardId=identity(badge),ref=col.doc(awardId),prior=await tx.get(ref);
   if(prior.exists){const previous=checked(prior.data(),awardId,inst,uid);if(await revocation(tx,root,uid,previous))revoked++;else already++;continue;}
   const row={awardId,institutionId:inst,studentUid:uid,badge,catalogRevision:catalog.revision,earnedAtMs:now,metrics,walletDigest:report.previewDigest};pending.push([ref,{...row,receiptDigest:digest(row)}]);}
  for(const [ref,row] of pending)tx.create(ref,row);
  if(pending.length)tx.create(db.collection('foundation_audit').doc(),{actor:uid,action:'recognition_badges_claimed',institutionId:inst,awardIds:pending.map(([,r])=>r.awardId),catalogRevision:catalog.revision,walletDigest:report.previewDigest,createdAt:timestamp()});
  return {scope:SCOPE,created:pending.length,already,revoked};
 });
}
function target(input,admin,auth){if(!exact(input,admin?['institutionId','studentUid','cursor']:['institutionId','cursor'])||(input.cursor!==null&&!validHash(input.cursor)))throw Error('invalid_recognition_award_request');const inst=L.identifier(input.institutionId,L.INST);if(admin){assertRoot(auth);if(typeof input.studentUid!=='string'||!L.UID.test(input.studentUid)||/^__.*__$/.test(input.studentUid))throw Error('invalid_recognition_award_request');}else L.member(auth,inst,['student']);return {inst,uid:admin?input.studentUid:auth.uid};}
async function list({db,auth,input,admin=false}){
 const {inst,uid}=target(input,admin,auth),root=db.collection('institutions').doc(inst),col=W.refs(root,uid).profile.collection('awards');
 return db.runTransaction(async tx=>{let q=col.orderBy('__name__');if(input.cursor!==null){const prior=await tx.get(col.doc(input.cursor));if(!prior.exists)throw Error('invalid_recognition_award_cursor');checked(prior.data(),input.cursor,inst,uid);q=q.startAfter(input.cursor);}const page=await tx.get(q.limit(21)),items=[];for(const d of page.docs.slice(0,20)){const row=checked(d.data(),d.id,inst,uid);items.push(view(row,await revocation(tx,root,uid,row),admin));}return {scope:SCOPE,items,nextCursor:page.size>20?items.at(-1).awardId:null};});
}
function revocationRequest(input,auth,now){const actor=assertRoot(auth);if(!exact(input,['institutionId','studentUid','awardId','awardDigest','reason'])||!validHash(input.awardId)||!validHash(input.awardDigest)||typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500||/[\u0000-\u001f\u007f<>]/u.test(input.reason)||!Number.isSafeInteger(now)||now<1)throw Error('invalid_recognition_award_revocation');const {inst,uid}=target({institutionId:input.institutionId,studentUid:input.studentUid,cursor:null},true,auth);return {actor,inst,uid};}
async function readRevocationTarget(tx,root,uid,input,now){const col=W.refs(root,uid).profile.collection('awards'),snap=await tx.get(col.doc(input.awardId));if(!snap.exists)throw Error('invalid_recognition_award_not_found');const row=checked(snap.data(),input.awardId,root.id,uid);if(row.receiptDigest!==input.awardDigest||now<row.earnedAtMs)throw Error('invalid_recognition_award_conflict');return {row,existing:await revocation(tx,root,uid,row)};}
function writeRevocation(tx,db,root,uid,row,actor,reason,now,timestamp,approval=null){const body={institutionId:root.id,studentUid:uid,awardId:row.awardId,awardDigest:row.receiptDigest,actor,reason:reason.trim(),revokedAtMs:now,...(approval?{approval}: {})};const r={...body,digest:digest(body)};tx.create(revocations(root,uid).doc(row.awardId),r);tx.create(db.collection('foundation_audit').doc(),{actor,action:'recognition_badge_revoked',institutionId:root.id,studentUid:uid,awardId:row.awardId,reason:r.reason,digest:r.digest,...(approval?{approval}:{}),createdAt:timestamp()});return {scope:SCOPE,revoked:true,award:view(row,r,true)};}
// Kept for internal compatibility tests; no direct callable uses this path.
async function revoke({db,auth,input,now=Date.now(),timestamp}){const {actor,inst,uid}=revocationRequest(input,auth,now),root=db.collection('institutions').doc(inst);return db.runTransaction(async tx=>{const {row,existing}=await readRevocationTarget(tx,root,uid,input,now);if(existing)return {scope:SCOPE,revoked:false,award:view(row,existing,true)};return writeRevocation(tx,db,root,uid,row,actor,input.reason,now,timestamp);});}
module.exports={SCOPE,identity,claim,list,revoke,revocationRequest,readRevocationTarget,writeRevocation};
