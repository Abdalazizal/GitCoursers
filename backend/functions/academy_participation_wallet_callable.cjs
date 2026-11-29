'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {readWallet,validateRequest}=require('./academy_participation_wallet.cjs');
exports.academyParticipationWallet=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 try{const input=req.data||{},plan=validateRequest(input);assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,plan.institutionId);return await readWallet({db:getFirestore(),auth:req.auth,input});}
 catch(e){const msg=String(e?.message||'');if(msg==='permission_denied'||msg.startsWith('foundation_'))throw new HttpsError('permission-denied','wallet_access_denied');throw new HttpsError('failed-precondition',/^(invalid_wallet_|wallet_)[a-z_]+$/.test(msg)?msg:'wallet_read_failed');}
});

const Reconciliation=require('./academy_wallet_reconciliation.cjs');
exports.academyParticipationWalletAudit=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{const input=Reconciliation.request(req.data,'student');assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,input.institutionId);return await Reconciliation.studentAudit({db:getFirestore(),auth:req.auth,input});}
 catch(e){const msg=String(e?.message||'');if(msg==='permission_denied'||msg.startsWith('foundation_'))throw new HttpsError('permission-denied','wallet_access_denied');throw new HttpsError('failed-precondition',/^invalid_wallet_reconciliation_[a-z_]+$/.test(msg)?msg:'wallet_audit_failed');}
});

const Backfill=require('./academy_wallet_backfill.cjs');
exports.academyParticipationBackfill=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:120},async req=>{
 try{const input=Backfill.request(req.data);assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,input.institutionId);return await Backfill.run({db:getFirestore(),auth:req.auth,input,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){const msg=String(e?.message||'');if(msg==='permission_denied'||msg.startsWith('foundation_'))throw new HttpsError('permission-denied','wallet_access_denied');throw new HttpsError('failed-precondition',/^invalid_wallet_(backfill_|extended_audit_)[a-z_]+$/.test(msg)?msg:'wallet_backfill_failed');}
});

const Jobs=require('./academy_wallet_audit_jobs.cjs');
exports.foundationWalletAuditJob=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:120},async req=>{
 try{await verifyLiveAuth(req.auth);return await Jobs.run({db:getFirestore(),auth:req.auth,input:req.data,lookupStudent:async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e.code==='auth/user-not-found')return null;throw e;}},timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){const msg=String(e?.message||'');throw new HttpsError(msg.startsWith('foundation_')?'permission-denied':'failed-precondition',/^invalid_wallet_job_[a-z_]+$/.test(msg)?msg:'wallet_audit_job_failed');}
});
exports.foundationWalletDirectory=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{await verifyLiveAuth(req.auth);return await require('./academy_wallet_directory.cjs').list({db:getFirestore(),auth:req.auth,input:req.data});}
 catch(e){const msg=String(e?.message||'');throw new HttpsError(msg.startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_directory_failed');}
});

const Worker=require('./academy_wallet_audit_worker.cjs');
const lookupUser=async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e.code==='auth/user-not-found')return null;throw e;}};
exports.foundationWalletAuditJobs=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{await verifyLiveAuth(req.auth);return await Worker.list({db:getFirestore(),auth:req.auth,input:req.data});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_job_list_failed');}
});
exports.foundationWalletAuditWorkerStatus=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{await verifyLiveAuth(req.auth);return await Worker.status({db:getFirestore(),auth:req.auth,input:req.data});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_worker_status_failed');}
});
exports.academyWalletAuditWorker=require('firebase-functions/v2/scheduler').onSchedule({region:'us-central1',schedule:'every 2 minutes',maxInstances:1,concurrency:1,timeoutSeconds:110},async()=>{
 const report=await Worker.sweep({db:getFirestore(),lookupUser,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});console.info('wallet_audit_worker',report);
});
exports.foundationWalletAuditBatchStart=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120},async req=>{
 try{await verifyLiveAuth(req.auth);return await Worker.batchStart({db:getFirestore(),auth:req.auth,input:req.data,lookupUser,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_job_batch_failed');}
});

const BatchBackfill=require('./academy_wallet_batch_backfill.cjs');
exports.foundationWalletBatchBackfill=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:540},async req=>{
 try{await verifyLiveAuth(req.auth);return await BatchBackfill.run({db:getFirestore(),auth:req.auth,input:req.data,lookupUser,verifyActor:verifyLiveAuth,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_batch_backfill_failed');}
});
exports.foundationWalletAutomationPolicy=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{await verifyLiveAuth(req.auth);return await require('./academy_wallet_automation_policy.cjs').run({db:getFirestore(),auth:req.auth,input:req.data,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_automation_policy_failed');}
});
exports.foundationWalletBackfillHistory=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{await verifyLiveAuth(req.auth);return await require('./academy_wallet_backfill_history.cjs').list({db:getFirestore(),auth:req.auth,input:req.data});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_backfill_history_failed');}
});

exports.academyWalletVerificationStatus=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{const input=req.data;assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,input?.institutionId);const result=await require('./academy_wallet_verified_balance.cjs').studentStatus({db:getFirestore(),auth:req.auth,input});assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,input.institutionId);return result;}
 catch(e){const message=String(e?.message||'');throw new HttpsError(message==='permission_denied'||message.startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_verification_status_failed');}
});
exports.academyWalletSelfAudit=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:120},async req=>{
 try{const input=req.data;assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,input?.institutionId);const result=await require('./academy_wallet_self_audit.cjs').run({db:getFirestore(),auth:req.auth,input,lookupStudent:lookupUser,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,input.institutionId);return result;}
 catch(e){const message=String(e?.message||'');throw new HttpsError(message==='permission_denied'||message.startsWith('foundation_')?'permission-denied':'failed-precondition',/^invalid_wallet_(self_audit_|job_)[a-z_]+$/.test(message)?message:'wallet_self_audit_failed');}
});
exports.foundationWalletSelfAuditPolicy=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
 try{await verifyLiveAuth(req.auth);return await require('./academy_wallet_self_audit_policy.cjs').run({db:getFirestore(),auth:req.auth,input:req.data,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){const message=String(e?.message||'');throw new HttpsError(message.startsWith('foundation_')?'permission-denied':'failed-precondition',/^invalid_wallet_self_audit_[a-z_]+$/.test(message)?message:'wallet_self_audit_policy_failed');}
});

exports.foundationWalletBackfillDirectory=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:540},async req=>{
 try{return await require('./academy_backfill_directory_service.cjs').run({db:getFirestore(),auth:req.auth,input:req.data,lookupUser,verifyActor:verifyLiveAuth,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','wallet_backfill_directory_failed');}
});

exports.foundationWalletBackfillPlan=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:540},async req=>{
 try{return await require('./academy_backfill_plan_service.cjs').run({db:getFirestore(),auth:req.auth,input:req.data,lookupUser,verifyActor:verifyLiveAuth,timestamp:()=>require('firebase-admin/firestore').FieldValue.serverTimestamp()});}
 catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition',/^backfill_plan_[a-z_]+$/.test(e.message)?e.message:'wallet_backfill_plan_failed');}
});
