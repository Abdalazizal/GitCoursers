'use strict';
const crypto=require('node:crypto'),L=require('./knowledge_collaboration_logic.cjs'),R=require('./knowledge_share_revision.cjs');
const T=require('./knowledge_sync_transactions.cjs'),E=require('./knowledge_share_receipt/approved.cjs');
// Approval binds both content and identity to the observed revision. It is not
// an authorization credential: the normal live permission checks still apply.
function token({id,uid,current,data,result}){
 return crypto.createHash('sha256').update(JSON.stringify(['share-preview-v1',L.identifier(id),uid,current.revision,current.owner,current.recipient,current.role,current.editExpiresAtMs??null,current.title,current.markdown,data.expectedRevision,data.title,data.markdown,result.row.revision,result.row.title,result.row.markdown])).digest('hex');
}
async function commit({db,ref,uid,data,timestamp,verifyActor=async()=>{}}){
 if(!data||typeof data!=='object'||Array.isArray(data))throw Error('invalid');
 const {payload,envelope}=E.split(data);data=payload;
 if(!data||!/^([a-f0-9]{64})$/.test(data.approval??'')||Object.keys(data).some(k=>!['id','expectedRevision','title','markdown','approval'].includes(k))||L.identifier(data.id)!==ref.id)throw Error('invalid');
 return db.runTransaction(async tx=>{
  const current=(await tx.get(ref)).data();L.access(current,uid,true);const expected=R.revision(data.expectedRevision);R.revision(current.revision);
  const receipt=await E.prepare({tx,ref,uid,current,envelope,payload:{id:data.id,expectedRevision:expected,title:data.title,markdown:data.markdown,approval:data.approval},kind:'preview',authorize:verifyActor});
  if(receipt?.replay)return receipt.replay;
  if(expected>current.revision)throw Error('conflict');
  const base=expected<current.revision?await require('./knowledge_shared_draft/base_snapshot.cjs').historical({tx,db,ref,uid,current,revision:expected}):undefined;
  const result=R.update(current,data,uid,base);
  if(token({id:data.id,uid,current,data,result})!==data.approval)throw Error('conflict');
  await verifyActor();L.access(current,uid,true);
  if(!result.unchanged){T.archiveShare(tx,ref,current);tx.set(ref,{...result.row,updatedAt:timestamp()});}
  return {...R.view(result.row,uid),unchanged:result.unchanged,merged:result.merged,...(receipt?receipt.write(result):{})};
 });
}
module.exports={token,commit};
