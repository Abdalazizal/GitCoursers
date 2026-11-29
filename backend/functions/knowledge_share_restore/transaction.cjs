'use strict';
const C=require('./contract.cjs'),R=require('../knowledge_share_revision.cjs'),T=require('../knowledge_sync_transactions.cjs'),E=require('../knowledge_share_receipt/approved.cjs');
async function run({db,ref,uid,data,commit,authorize,timestamp}){
 const {payload,envelope}=C.request(data,ref.id,commit);
 return db.runTransaction(async tx=>{
  const current=(await tx.get(ref)).data();C.owner(current,uid);
  const receipt=commit?await E.prepare({tx,ref,uid,current,envelope,payload,kind:'restore',authorize}):null;
  if(receipt?.replay)return receipt.replay;
  if(current.revision!==payload.expectedRevision)throw Error('conflict');
  const base=(await tx.get(ref.collection('history').doc(String(payload.revision)))).data();
  const {result,approval}=C.prepare({id:ref.id,uid,current,base,payload});
  if(commit&&approval!==payload.approval)throw Error('conflict');
  await authorize();C.owner(current,uid);
  if(!commit)return {current:R.view(current,uid),proposed:R.view(result.row,uid),sourceRevision:payload.revision,unchanged:result.unchanged,approval};
  if(!result.unchanged){T.archiveShare(tx,ref,current);tx.set(ref,{...result.row,updatedAt:timestamp()});}
  return {...R.view(result.row,uid),...receipt.write(result)};
 });
}
module.exports={run};
