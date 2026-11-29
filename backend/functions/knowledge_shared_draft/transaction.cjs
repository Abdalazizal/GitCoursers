'use strict';
const B=require('./base_snapshot.cjs'),C=require('./contract.cjs'),L=require('../knowledge_collaboration_logic.cjs'),R=require('../knowledge_share_revision.cjs');
async function run({db,ref,uid,data,action,authorize,clock=Date.now}){
 const input=C.parse(data,action),draftRef=C.collection(db,uid).doc(ref.id);
 return db.runTransaction(async tx=>{
  // Deleting one's own draft remains possible after revocation, without reading the share.
  const current=action==='delete'?null:(await tx.get(ref)).data();
  if(action!=='delete')L.access(current,uid,true,clock());
  const row=C.stored((await tx.get(draftRef)).data(),uid);
  if(action==='read'){
   let base=null;
   if(!row.deleted){const source=await B.historical({tx,db,ref,uid,current,revision:row.baseRevision});
    if(source?.revision===row.baseRevision)base={...R.view(current,uid),...C.content(source),revision:source.revision};}
   await authorize();L.access(current,uid,true,clock());
   return {...C.state(row),base,current:R.view(current,uid)};
  }
  if(input.expectedVersion!==row.version)throw Error('conflict');
  if(action==='delete'){
   await authorize();if(row.deleted)return C.state(row);
   const next={schema:1,uid,version:row.version+1,deleted:true};tx.set(draftRef,next);return C.state(next);
  }
  if(action!=='save')throw Error('invalid');
  const source=await B.historical({tx,db,ref,uid,current,revision:input.baseRevision});
  if(source?.revision!==input.baseRevision)throw Error('conflict');
  const baseSnapshot=B.capture(source,input.baseRevision);
  await authorize();L.access(current,uid,true,clock());
  if(!row.deleted&&row.baseRevision===input.baseRevision&&row.title===input.title&&row.markdown===input.markdown&&row.baseSnapshot)return C.state(row);
  const next={schema:1,uid,version:row.version+1,deleted:false,baseRevision:input.baseRevision,baseSnapshot,title:input.title,markdown:input.markdown,updatedAtMs:clock()};
  C.stored(next,uid);tx.set(draftRef,next);return C.state(next);
 });
}
module.exports={run};
