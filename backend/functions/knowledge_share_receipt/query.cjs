'use strict';
const C=require('./contract.cjs'),H=require('./history.cjs'),D=require('../knowledge_shared_draft/contract.cjs'),L=require('../knowledge_collaboration_logic.cjs'),R=require('../knowledge_share_revision.cjs');
async function run({db,ref,uid,data,authorize,mode}){
 if(!data||typeof data!=='object'||Array.isArray(data)||L.identifier(data.id)!==ref.id)throw Error('invalid');
 const allowed=mode==='lookup'?['id','operationId']:['id','before','limit'];
 if(Object.keys(data).some(k=>!allowed.includes(k)))throw Error('invalid');
 const target=ref.collection('edit_receipts').doc(D.key(uid));
 return db.runTransaction(async tx=>{
  const current=(await tx.get(ref)).data();L.access(current,uid,true);R.revision(current.revision);
  const latest=C.stored((await tx.get(target)).data(),uid);H.ids(latest);
  const result=mode==='lookup'?{...C.publicReceipt(await H.find({tx,target,latest,uid,operationId:data.operationId})),currentRevision:current.revision}: {...await H.page({tx,target,latest,uid,before:data.before??null,limit:data.limit??10}),currentRevision:current.revision};
  await authorize();L.access(current,uid,true);return result;
 });
}
module.exports={run};
