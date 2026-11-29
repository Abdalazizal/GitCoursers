'use strict';
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const W=require('./academy_participation_wallet.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const hex=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
async function list({db,auth,input}){
 assertRoot(auth);if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==2||!Object.hasOwn(input,'cursor')||!Object.hasOwn(input,'institutionId')||(input.cursor!==null&&!hex(input.cursor)))throw Error('invalid_wallet_directory_request');
 const inst=L.identifier(input.institutionId,L.INST),root=db.collection('institutions').doc(inst),col=root.collection('academy_participation_wallets');
 return db.runTransaction(async tx=>{let q=col.orderBy('__name__');if(input.cursor!==null)q=q.startAfter(input.cursor);const page=await tx.get(q.limit(51)),items=page.docs.slice(0,50).map(d=>{const r=d.data(),uid=r?.studentUid;if(r?.institutionId!==inst||typeof uid!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(uid)||/^__.*__$/.test(uid)||createHash('sha256').update(JSON.stringify(uid)).digest('hex')!==d.id)return {walletId:d.id,studentUid:null,status:'invalid_identity'};try{W.validateProfile(r,inst,uid);return {walletId:d.id,studentUid:uid,status:'unchecked',points:r.points,revision:r.revision,assignmentCount:r.assignmentCount,quizCount:r.quizCount};}catch(_){return {walletId:d.id,studentUid:uid,status:'invalid_counters'};}});return {scope:'institution_wallet_directory_unverified_aggregates',items,nextCursor:page.size>50?items.at(-1).walletId:null};});
}
module.exports={list};
