'use strict';
const C=require('./contract.cjs'),S=require('./sessions.cjs'),L=require('../knowledge_collaboration_logic.cjs');
async function pulse({db,ref,uid,data,authorize,clock=Date.now}){
 const {id,mode}=S.input(data,ref);
 return db.runTransaction(async tx=>{
  const row=(await tx.get(ref)).data();L.access(row,uid);
  const role=C.actor(row,uid),peerRole=role==='owner'?'recipient':'owner',col=ref.collection('presence'),mine=col.doc(role),other=col.doc(peerRole);
  const previous=(await tx.get(mine)).data(),peer=(await tx.get(other)).data();
  await authorize();const now=clock(),record=S.next(row,uid,role,previous,id,mode,now),view=S.peer(row,peer,peerRole,now,{includeCount:true});
  tx.set(mine,record);return {peer:view,ttlMs:C.TTL_MS};
 });
}
module.exports={pulse};
