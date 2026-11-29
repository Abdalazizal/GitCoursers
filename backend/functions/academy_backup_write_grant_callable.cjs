'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const S=require('./academy_backup_write_grant_store.cjs'),D=require('./academy_delegated_policy_backup.cjs');
const options={region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120};
const deps=()=>({db:getFirestore(),verifyActor:verifyLiveAuth,timestamp:()=>FieldValue.serverTimestamp(),lookupUser:uid=>getAuth().getUser(uid)});
exports.foundationBackupWriteGrant=onCall(options,async req=>{try{return await S.manage({...deps(),auth:req.auth,input:req.data});}catch(e){throw new HttpsError(e.message==='backup_write_grant_conflict'?'aborted':'permission-denied','backup_write_grant_unavailable');}});
exports.academyDelegatedPolicyBackup=onCall(options,async req=>{try{return await D.run({...deps(),auth:req.auth,input:req.data});}catch(_){throw new HttpsError('permission-denied','delegated_backup_unavailable');}});

const R=require('./academy_backup_write_grant_registry.cjs'),Self=require('./academy_backup_write_grant_self.cjs');
function readRoute(run){return onCall(options,async req=>{try{return await run({...deps(),auth:req.auth,input:req.data});}catch(e){throw new HttpsError(e.message==='backup_write_grant_conflict'?'aborted':'permission-denied','backup_write_grant_read_unavailable');}});}
exports.foundationBackupWriteGrantDirectory=readRoute(R.directory);
exports.foundationBackupWriteGrantHistory=readRoute(R.history);
exports.academyOwnBackupWriteGrant=readRoute(Self.run);
