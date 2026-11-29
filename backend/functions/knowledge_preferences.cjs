'use strict';
const {txAll}=require('./tx_all.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');const {getFirestore,FieldValue}=require('firebase-admin/firestore');const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');const L=require('./knowledge_preferences_logic.cjs');
const G=require('./knowledge_private_callable_guard.cjs');
const wrap=fn=>onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 const authorize=G.guard(req.auth,verifyLiveAuth);
 try{return await G.withGuard(authorize,async()=>{const db=getFirestore();return fn(db,db.collection('knowledge_private_preferences').doc(req.auth.uid),req.data,authorize);});}
 catch(e){throw new HttpsError(({invalid:'invalid-argument',conflict:'aborted',missing:'not-found',knowledge_account_denied:'permission-denied'})[e.message]||'internal','preferences_failed');}
});
exports.knowledgeReadPreferences=wrap(async(db,ref)=>{const s=await ref.get();return s.exists?L.checked(s.data()):{revision:0,payload:null};});
exports.knowledgeWritePreferences=wrap(async(db,ref,data,authorize)=>{const input=L.validate(data);return db.runTransaction(async tx=>{const s=await tx.get(ref);const row=L.next(s.data(),input);await authorize();archive(tx,ref,s);tx.set(ref,{...row,updatedAt:FieldValue.serverTimestamp()});return {revision:row.revision};});});

const T=require('./knowledge_sync_transactions.cjs');
const archive=T.archivePreferences;
exports.knowledgeListPreferencesHistory=wrap(async(db,ref)=>{const rows=await ref.collection('history').orderBy('revision','desc').limit(10).get();return {items:rows.docs.map(d=>{const r=L.checked(d.data());return {revision:r.revision,count:JSON.parse(r.payload).templates.length};})};});
exports.knowledgeRestorePreferencesHistory=wrap(async(db,ref,data,authorize)=>{const revision=L.historyRevision(data);return db.runTransaction(async tx=>{const [current,previous]=await txAll([tx.get(ref),tx.get(ref.collection('history').doc(String(revision)))]);if(!current.exists||!previous.exists)throw Error('missing');const row=L.restore(current.data(),previous.data(),data.expectedRevision);await authorize();archive(tx,ref,current);tx.set(ref,{...row,updatedAt:FieldValue.serverTimestamp()});return {revision:row.revision};});});

const M=require('./knowledge_preferences_merge.cjs');
exports.knowledgePreviewPreferencesMerge=wrap(async(db,ref,data)=>{
 const snap=await ref.get();const result=M.prepare(snap.data(),data);
 return {revision:result.revision,...result.summary};
});
exports.knowledgeMergePreferences=wrap(async(db,ref,data,authorize)=>T.mergePreferences({db,ref,data,authorize,timestamp:()=>FieldValue.serverTimestamp()}));

const R=require('./knowledge_preferences_resolution.cjs');
exports.knowledgePreviewPreferencesResolution=wrap(async(db,ref,data)=>{
 const snap=await ref.get();return R.plan(snap.data(),data);
});
exports.knowledgeResolvePreferences=wrap(async(db,ref,data,authorize)=>T.resolvePreferences({db,ref,data,authorize,timestamp:()=>FieldValue.serverTimestamp()}));
