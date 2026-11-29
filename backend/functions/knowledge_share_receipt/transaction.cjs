'use strict';
const H=require('./history.cjs');
const C=require('./contract.cjs'),D=require('../knowledge_shared_draft/contract.cjs'),L=require('../knowledge_collaboration_logic.cjs'),R=require('../knowledge_share_revision.cjs'),T=require('../knowledge_sync_transactions.cjs');
async function run({db,ref,uid,data,readOnly=false,authorize,timestamp}){
 const input=readOnly?null:C.request(data),receiptRef=ref.collection('edit_receipts').doc(D.key(uid));
 return db.runTransaction(async tx=>{
  const current=(await tx.get(ref)).data();L.access(current,uid,true);R.revision(current.revision);
  const receipt=C.stored((await tx.get(receiptRef)).data(),uid);
  H.ids(receipt);
  if(readOnly){await authorize();L.access(current,uid,true);return {...C.publicReceipt(receipt),currentRevision:current.revision};}
  const digest=C.digest(input);
  if(receipt?.operationId===input.operationId){
   if(receipt.digest!==digest)throw Error('conflict');
   await authorize();L.access(current,uid,true);
   if(current.revision!==receipt.resultRevision)throw Error('conflict');
   return {...R.view(current,uid),...C.publicReceipt(receipt),replayed:true};
  }
  H.assertUnused(receipt,input.operationId);
  if(input.expectedSequence!==(receipt?.sequence??0))throw Error('conflict');
  let base;if(input.expectedRevision<current.revision)base=await require('../knowledge_shared_draft/base_snapshot.cjs').historical({tx,db,ref,uid,current,revision:input.expectedRevision});
  const result=R.update(current,input,uid,base);
  await authorize();L.access(current,uid,true);
  const next={schema:1,uid,sequence:input.expectedSequence+1,operationId:input.operationId,digest,resultRevision:result.row.revision,unchanged:result.unchanged,merged:result.merged};
  C.stored(next,uid);
  if(!result.unchanged){T.archiveShare(tx,ref,current);tx.set(ref,{...result.row,updatedAt:timestamp()});}
  tx.set(receiptRef,H.archive(tx,receiptRef,receipt,next));return {...R.view(result.row,uid),...C.publicReceipt(next),replayed:false};
 });
}
module.exports={run};
