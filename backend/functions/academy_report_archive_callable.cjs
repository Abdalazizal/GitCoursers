'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {run}=require('./academy_report_archive_service.cjs');
exports.foundationEnterpriseReportArchive=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120},async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor:verifyLiveAuth,timestamp:()=>FieldValue.serverTimestamp()});}catch(e){throw new HttpsError('failed-precondition',e?.message==='report_archive_cooldown'?'report_archive_cooldown':'report_archive_failed');}});
