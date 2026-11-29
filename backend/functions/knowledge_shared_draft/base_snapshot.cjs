'use strict';
const L=require('../knowledge_collaboration_logic.cjs');
const C=require('./contract.cjs');
function capture(source,revision){
 if(!source||source.revision!==revision||typeof source.title!=='string'||!source.title.trim())throw Error('conflict');
 return {revision,...C.content(source)};
}
function preserved(row,revision){
 if(!row||row.deleted||row.baseRevision!==revision||!row.baseSnapshot)return undefined;
 return capture(row.baseSnapshot,revision);
}
// Only the actor's own server-created checkpoint can supply a pruned base.
// All call sites revalidate live permission before any committed write.
async function historical({tx,db,ref,uid,current,revision}){
 L.access(current,uid,true);
 if(revision===current.revision)return current;
 if(revision>current.revision)return undefined;
 const archived=(await tx.get(ref.collection('history').doc(String(revision)))).data();
 if(archived!==undefined)return archived;
 const row=C.stored((await tx.get(C.collection(db,uid).doc(ref.id))).data(),uid);
 return preserved(row,revision);
}
module.exports={capture,preserved,historical};
