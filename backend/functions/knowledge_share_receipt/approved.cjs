'use strict';
const H=require('./history.cjs');
const C=require('./contract.cjs'),D=require('../knowledge_shared_draft/contract.cjs'),L=require('../knowledge_collaboration_logic.cjs'),R=require('../knowledge_share_revision.cjs');
// Optional receipt envelope for legacy approved-merge endpoints. Digest binds
// operation kind and the full canonical request (including approval).
function split(data){
 if(!data||typeof data!=='object'||Array.isArray(data))throw Error('invalid');
 const has=Object.hasOwn(data,'operationId')||Object.hasOwn(data,'expectedSequence');
 if(!has)return {payload:data,envelope:null};
 const {operationId,expectedSequence,...payload}=data;
 if(typeof operationId!=='string'||! /^[a-f0-9]{32}$/.test(operationId))throw Error('invalid');
 return {payload,envelope:{operationId,expectedSequence:D.version(expectedSequence)}};
}
async function prepare({tx,ref,uid,current,envelope,payload,kind,authorize}){
 if(!envelope)return null;
 const target=ref.collection('edit_receipts').doc(D.key(uid));
 const previous=C.stored((await tx.get(target)).data(),uid);
 H.ids(previous);
 const digest=C.digest([kind,payload,envelope]);
 if(previous?.operationId===envelope.operationId){
  if(previous.digest!==digest||current.revision!==previous.resultRevision)throw Error('conflict');
  await authorize();L.access(current,uid,true);
  return {replay:{...R.view(current,uid),...C.publicReceipt(previous),replayed:true}};
 }
 H.assertUnused(previous,envelope.operationId);
 if(envelope.expectedSequence!==(previous?.sequence??0))throw Error('conflict');
 return {write(result){const next={schema:1,uid,sequence:envelope.expectedSequence+1,operationId:envelope.operationId,digest,resultRevision:result.row.revision,unchanged:result.unchanged,merged:result.merged};C.stored(next,uid);tx.set(target,H.archive(tx,target,previous,next));return {...C.publicReceipt(next),replayed:false};}};
}
module.exports={split,prepare};
