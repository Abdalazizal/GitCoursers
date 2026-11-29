'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const L=require('./knowledge_snapshot_logic.cjs');
const G=require('./knowledge_private_callable_guard.cjs');
const wrap=fn=>onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 const authorize=G.guard(req.auth,verifyLiveAuth);
 try{return await G.withGuard(authorize,async()=>{const db=getFirestore();return fn(db,db.collection('knowledge_private_snapshots').doc(req.auth.uid),req.data,authorize);});}
 catch(e){if(e.message==='knowledge_account_denied')throw new HttpsError('permission-denied','account_check_failed');if(e.message==='snapshot_missing')throw new HttpsError('not-found',e.message);if(e.message==='invalid_snapshot')throw new HttpsError('invalid-argument',e.message);if(e.message==='snapshot_conflict')throw new HttpsError('aborted',e.message);throw new HttpsError('internal','snapshot_failed');}
});
exports.knowledgeReadPrivateSnapshot=wrap(async(db,ref)=>{const s=await ref.get();if(!s.exists)return {revision:0,payload:null,count:0};return L.checkedHistory(s.data());});
exports.knowledgeWritePrivateSnapshot=wrap(async(db,ref,data,authorize)=>{const input=L.validateSnapshot(data);return db.runTransaction(async tx=>{const s=await tx.get(ref);const previousChecked=s.exists?L.checkedHistory(s.data()):null;const next=L.nextSnapshot(previousChecked,input);if(previousChecked&&previousChecked.digest===next.digest)return {revision:previousChecked.revision,count:previousChecked.count,digest:previousChecked.digest,unchanged:true};await authorize();if(s.exists){const previous=s.data();tx.set(ref.collection('history').doc(String(previous.revision)),previous);if(previous.revision>10)tx.delete(ref.collection('history').doc(String(previous.revision-10)));}tx.set(ref,{...next,updatedAt:FieldValue.serverTimestamp()});return {revision:next.revision,count:next.count,digest:next.digest};});});

exports.knowledgeListPrivateHistory=wrap(async(db,ref)=>{
 const rows=await ref.collection('history').orderBy('revision','desc').limit(10).get();
 return {items:rows.docs.map(d=>{const {revision,count,digest,updatedAt}=d.data();return {revision,count,digest,updatedAtMs:updatedAt?.toMillis?.()??null};})};
});
exports.knowledgeReadPrivateHistory=wrap(async(db,ref,data)=>{
 const revision=L.validateHistoryRevision(data);const s=await ref.collection('history').doc(String(revision)).get();
 if(!s.exists)throw Error('snapshot_missing');return L.checkedHistory(s.data());
});

exports.knowledgeComparePrivateSnapshot=wrap(async(db,ref,data)=>{
 const input=L.validateSnapshot(data);const s=await ref.get();
 if(!s.exists)return {revision:0,localOnly:input.count,remoteOnly:0,changed:0,identical:0};
 const remote=L.checkedHistory(s.data());return {revision:remote.revision,...L.compareSnapshots(input.payload,remote.payload)};
});

exports.knowledgeUnionPrivateSnapshot=wrap(async(db,ref,data,authorize)=>{
 const input=L.validateSnapshot(data);
 return db.runTransaction(async tx=>{
  const s=await tx.get(ref);
  const previous=s.exists?L.checkedHistory(s.data()):null;
  if((previous?.revision??0)!==input.expectedRevision)throw Error('snapshot_conflict');
  const merged=previous?L.unionSnapshots(input.payload,previous.payload):input;
  if(previous&&merged.digest===previous.digest)return {revision:previous.revision,count:previous.count,unchanged:true};
  const next=L.nextSnapshot(previous,{...merged,expectedRevision:input.expectedRevision});
  await authorize();if(previous){tx.set(ref.collection('history').doc(String(previous.revision)),s.data());if(previous.revision>10)tx.delete(ref.collection('history').doc(String(previous.revision-10)));}
  tx.set(ref,{...next,updatedAt:FieldValue.serverTimestamp()});
  return {revision:next.revision,count:next.count,unchanged:false};
 });
});

exports.knowledgeMergePrivateSnapshot=wrap(async(db,ref,data,authorize)=>{
 const input=L.validateSnapshot(data);
 return db.runTransaction(async tx=>{
  const s=await tx.get(ref);const previous=s.exists?s.data():null;
  if((previous?.revision??0)!==input.expectedRevision)throw Error('snapshot_conflict');
  const merged=previous?L.unionSnapshots(input.payload,L.checkedHistory(previous).payload):{...input,added:input.count};
  if(previous&&merged.added===0)return {revision:previous.revision,count:previous.count,added:0};
  const next=L.nextSnapshot(previous,{...merged,expectedRevision:input.expectedRevision});
  await authorize();if(previous){tx.set(ref.collection('history').doc(String(previous.revision)),previous);if(previous.revision>10)tx.delete(ref.collection('history').doc(String(previous.revision-10)));}
  tx.set(ref,{...next,updatedAt:FieldValue.serverTimestamp()});
  return {revision:next.revision,count:next.count,added:merged.added};
 });
});

// Explicit keep-both preview and transaction. Bound to the authenticated UID.
exports.knowledgePreviewPrivateResolution=wrap(async(db,ref,data)=>{
 const s=await ref.get();return require('./knowledge_document_resolution.cjs').plan(s.exists?s.data():null,data);
});
exports.knowledgeCommitPrivateResolution=wrap(async(db,ref,data,authorize)=>require('./knowledge_document_resolution_transaction.cjs').resolve({db,ref,data,authorize,timestamp:()=>FieldValue.serverTimestamp()}));
