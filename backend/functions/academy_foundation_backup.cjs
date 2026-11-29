'use strict';
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const L=require('./academy_foundation_backup_logic.cjs');
const P=require('./academy_foundation_policy.cjs');
const G=require('./academy_foundation_governance_policy.cjs');
const T=require('./academy_foundation_backup_transaction.cjs');
function callable(fn){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{await verifyLiveAuth(req.auth);return await fn(req.data||{},req.auth);}catch(e){
  const msg=String(e?.message||'');if(/^(invalid_|foundation_)/.test(msg))throw new HttpsError('failed-precondition',msg);
  console.error('foundation backup failed',e?.code||'unknown');throw new HttpsError('internal','foundation_backup_failed');
 }
});}
exports.foundationCreateSettingsBackup=callable(async(input,auth)=>{
 if(input.includeGovernance!==undefined&&typeof input.includeGovernance!=='boolean')throw Error('invalid_backup_settings');
 if(input.includePolicy!==undefined&&typeof input.includePolicy!=='boolean')throw Error('invalid_backup_settings');
 return T.createSettingsBackup({db:getFirestore(),auth,includePolicy:input.includePolicy===true,includeGovernance:input.includeGovernance===true,timestamp:()=>FieldValue.serverTimestamp()});
});
exports.foundationListSettingsBackups=callable(async(input,auth)=>{
 assertRoot(auth);const limit=Number.isInteger(input.limit)?Math.max(1,Math.min(50,input.limit)):20;
 const snap=await getFirestore().collection('foundation_settings_backups').orderBy('createdAt','desc').limit(limit).get();
 return {backups:snap.docs.map(d=>({id:d.id,sha256:d.data().sha256,createdBy:d.data().createdBy,status:d.data().status||'available',includesPolicy:[2,3].includes(d.data().schemaVersion),includesGovernance:d.data().schemaVersion===3,createdAt:d.data().createdAt?.toDate?.()?.toISOString()||null}))};
});
exports.foundationPreviewSettingsRestore=callable(async(input,auth)=>{
 assertRoot(auth);if(typeof input.snapshotId!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(input.snapshotId))throw Error('invalid_snapshot_id');
 const db=getFirestore(),snap=await db.collection('foundation_settings_backups').doc(input.snapshotId).get();
 if(!snap.exists||snap.data().status!=='available')throw Error('invalid_snapshot_id');
 const saved=L.decodeBackup(snap.data());
 const current=await db.runTransaction(async tx=>({settings:await T.readSettingsTx(tx,db),policy:saved.policy?P.fromSnapshot(await tx.get(P.ref(db))):undefined,governance:saved.governance?G.fromSnapshot(await tx.get(G.ref(db))):undefined}));
 return {snapshotId:snap.id,sha256:snap.data().sha256,currentSha256:L.snapshotHash(current.settings,current.policy,current.governance),includesPolicy:!!saved.policy,includesGovernance:!!saved.governance,changes:L.previewChanges(saved,current)};
});
// Restore is deliberately restricted to allowlisted configuration values, not identities, permissions or secrets.
exports.foundationRestoreSettingsBackup=callable(async(input,auth)=>{
 const uid=assertRoot(auth),plan=L.validateRestore(input,auth),db=getFirestore();
 if(plan.expectedCurrentSha256===undefined)throw Error('invalid_restore_preview_required');
 const {snapshotId}=plan;
 const operation=db.collection('foundation_operations').doc();
 const now=Date.now();
 await operation.create({kind:'settings_restore',status:'pending',actorUid:uid,snapshotId,createdAtMs:now,updatedAtMs:now});
 try{return await T.commitSettingsRestore({db,auth,input,operation,timestamp:()=>FieldValue.serverTimestamp(),lookupOwner:async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')return null;throw e;}}});}
 catch(e){await T.markRestoreFailed({db,operation}).catch(()=>{});throw e;}
});
