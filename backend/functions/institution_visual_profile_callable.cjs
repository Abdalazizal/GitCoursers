'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const S=require('./institution_visual_profile_store.cjs');
const wrap=fn=>onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 const authorize=async()=>{if(!req.auth||req.auth.token.email_verified!==true)throw Error('denied');try{await verifyLiveAuth(req.auth);}catch{throw Error('denied');}};
 try{await authorize();const db=getFirestore();return await fn({db,ref:db.collection('institution_private_visual_profiles').doc(req.auth.uid),data:req.data,authorize,timestamp:()=>FieldValue.serverTimestamp()});}
 catch(e){throw new HttpsError(({invalid:'invalid-argument',conflict:'aborted',missing:'not-found',corrupt:'data-loss',denied:'permission-denied'})[e.message]||'internal','visual_profile_failed');}
});
exports.institutionReadVisualProfile=wrap(S.read);
exports.institutionWriteVisualProfile=wrap(S.mutate);
exports.institutionListVisualHistory=wrap(S.history);
exports.institutionRestoreVisualHistory=wrap(args=>S.mutate({...args,restore:true}));
// Explicit, bounded pruning of selected historical visual profiles; current profile stays intact.
const P=require('./institution_visual_profile_prune.cjs');
exports.institutionPreviewVisualHistoryPrune=wrap(args=>P.run(args));
exports.institutionCommitVisualHistoryPrune=wrap(args=>P.run({...args,commit:true}));
