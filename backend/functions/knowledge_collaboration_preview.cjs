'use strict';
const L=require('./knowledge_collaboration_logic.cjs');
const R=require('./knowledge_share_revision.cjs');
const A=require('./knowledge_share_preview_approval.cjs');
// No writes or audit entries: the normal edit transaction must recheck access,
// expected revision and history. A preview is not permission to overwrite.
async function preview({db,ref,uid,data}){
 return db.runTransaction(async tx=>{
  const current=(await tx.get(ref)).data();L.access(current,uid,true);
  const expected=R.revision(data.expectedRevision);R.revision(current.revision);
  if(expected>current.revision)throw Error('conflict');
  let base;
  if(expected<current.revision)base=await require('./knowledge_shared_draft/base_snapshot.cjs').historical({tx,db,ref,uid,current,revision:expected});
  try{
   const result=R.update(current,data,uid,base);
   return {status:'ready',currentRevision:current.revision,proposed:R.view(result.row,uid),merged:result.merged,unchanged:result.unchanged,approval:A.token({id:ref.id,uid,current,data,result})};
  }catch(e){if(e.message!=='conflict')throw e;return {status:'conflict',currentRevision:current.revision};}
 });
}
module.exports={preview};
