'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {run}=require('./academy_report_trash_service.cjs');
exports.foundationReportTrash=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:60},async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor:verifyLiveAuth,timestamp:()=>FieldValue.serverTimestamp()});}catch(e){throw new HttpsError('failed-precondition',['report_trash_conflict','report_trash_pending','report_trash_approval_expired','report_trash_independent_approval','report_trash_recovery_period','report_trash_not_requester'].includes(e.message)?e.message:'report_trash_failed');}});
