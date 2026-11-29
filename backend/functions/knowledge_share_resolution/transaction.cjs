'use strict';
const C=require('./contract.cjs'),P=require('./plan.cjs'),A=require('./approval.cjs'),L=require('../knowledge_collaboration_logic.cjs'),R=require('../knowledge_share_revision.cjs'),T=require('../knowledge_sync_transactions.cjs');
const E=require('../knowledge_share_receipt/approved.cjs');
async function run({db,ref,uid,data,commit=false,timestamp,authorize=async()=>{}}){
 const {payload,envelope}=commit?E.split(data):{payload:data,envelope:null};
 const request=C.input(payload,commit);if(request.id!==ref.id)throw Error('invalid');
 return db.runTransaction(async tx=>{
  const current=(await tx.get(ref)).data();L.access(current,uid,true);
  R.revision(current.revision);
  const receipt=await E.prepare({tx,ref,uid,current,envelope,payload:request,kind:'resolution',authorize});
  if(receipt?.replay)return receipt.replay;
  if(current.revision!==request.expectedCurrentRevision)throw Error('conflict');
  C.historical(current,current.revision);
  const base=C.historical(request.baseRevision===current.revision?current:await require('../knowledge_shared_draft/base_snapshot.cjs').historical({tx,db,ref,uid,current,revision:request.baseRevision}),request.baseRevision);
  const plan=P.plan(base,request,current,request.choices);
  const approval=plan.status==='ready'?A.approval(uid,current,base,request,plan.proposed):null;
  await authorize();L.access(current,uid,true);
  if(!commit)return {...plan,baseRevision:base.revision,currentRevision:current.revision,approval};
  if(!approval||approval!==request.approval)throw Error('conflict');
  if(plan.proposed.title===current.title&&plan.proposed.markdown===current.markdown)return {...R.view(current,uid),unchanged:true,...(receipt?receipt.write({row:current,unchanged:true,merged:true}):{})};
  const row=L.edit(current,{...plan.proposed,expectedRevision:current.revision},uid);
  T.archiveShare(tx,ref,current);tx.set(ref,{...row,updatedAt:timestamp()});return {...R.view(row,uid),unchanged:false,...(receipt?receipt.write({row,unchanged:false,merged:true}):{})};
 });
}
module.exports={run};
