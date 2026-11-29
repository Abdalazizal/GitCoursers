'use strict';
const P=require('./knowledge_preferences_logic.cjs');
const M=require('./knowledge_preferences_merge.cjs');
const L=require('./knowledge_collaboration_logic.cjs');
const R=require('./knowledge_share_revision.cjs');
function archiveShare(tx,ref,row){
 tx.set(ref.collection('history').doc(String(row.revision)),{revision:row.revision,title:row.title,markdown:row.markdown,lastEditor:row.lastEditor});
 if(row.revision>10)tx.delete(ref.collection('history').doc(String(row.revision-10)));
}
function archivePreferences(tx,ref,snap){
 if(!snap.exists)return;
 const old=P.checked(snap.data());
 tx.set(ref.collection('history').doc(String(old.revision)),old);
 if(old.revision>10)tx.delete(ref.collection('history').doc(String(old.revision-10)));
}
async function editShare({db,ref,uid,data,timestamp,authorize=async()=>{}}){
 return db.runTransaction(async tx=>{
  const current=(await tx.get(ref)).data();L.access(current,uid,true);
  const expected=R.revision(data.expectedRevision);
  let base;
  if(expected<current.revision)base=await require('./knowledge_shared_draft/base_snapshot.cjs').historical({tx,db,ref,uid,current,revision:expected});
  const result=R.update(current,data,uid,base);
  await authorize();L.access(current,uid,true);
  if(!result.unchanged){archiveShare(tx,ref,current);tx.set(ref,{...result.row,updatedAt:timestamp()});}
  return {...R.view(result.row,uid),unchanged:result.unchanged,merged:result.merged};
 });
}
async function mergePreferences({db,ref,data,timestamp,authorize=async()=>{}}){
 return db.runTransaction(async tx=>{
  const snap=await tx.get(ref);const result=M.prepare(snap.data(),data);
  if(result.payload===null)throw Error('conflict');
  if(result.unchanged)return {revision:result.revision,payload:result.payload,unchanged:true};
  const row=P.next(snap.data(),P.validate({expectedRevision:result.revision,payload:result.payload}));
  await authorize();archivePreferences(tx,ref,snap);tx.set(ref,{...row,updatedAt:timestamp()});
  return {...row,unchanged:false};
 });
}
module.exports={editShare,mergePreferences,archiveShare,archivePreferences};

// Recompute the preview inside the transaction; stale previews never write.
async function resolvePreferences({db,ref,data,timestamp,authorize=async()=>{}}){
 const R=require('./knowledge_preferences_resolution.cjs');
 return db.runTransaction(async tx=>{
  const snap=await tx.get(ref);const result=R.commitPlan(snap.data(),data);
  if(result.unchanged)return {revision:result.revision,payload:result.payload,unchanged:true};
  const row=P.next(snap.data(),P.validate({expectedRevision:result.revision,payload:result.payload}));
  await authorize();archivePreferences(tx,ref,snap);tx.set(ref,{...row,updatedAt:timestamp()});
  return {...row,unchanged:false};
 });
}
module.exports.resolvePreferences=resolvePreferences;
