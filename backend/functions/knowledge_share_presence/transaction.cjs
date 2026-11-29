'use strict';
const C=require('./contract.cjs'),L=require('../knowledge_collaboration_logic.cjs');
async function pulse({db,ref,uid,data,authorize,clock=Date.now}){
 const mode=C.input(data,ref);
 return db.runTransaction(async tx=>{
  const row=(await tx.get(ref)).data();L.access(row,uid);
  const role=C.actor(row,uid),col=ref.collection('presence'),mine=col.doc(role),other=col.doc(role==='owner'?'recipient':'owner');
  const previous=(await tx.get(mine)).data(),peer=(await tx.get(other)).data();
  await authorize();const now=clock(),record=previous?.schema===2?require('./sessions.cjs').next(row,uid,role,previous,'legacy',mode,now):C.record(row,uid,mode,now),view=C.peer(row,peer,uid,now);
  tx.set(mine,record);return {peer:view,ttlMs:C.TTL_MS};
 });
}
module.exports={pulse};
