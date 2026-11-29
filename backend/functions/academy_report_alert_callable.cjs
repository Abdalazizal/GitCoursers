'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {run}=require('./academy_report_alert_service.cjs');
exports.foundationReportAlerts=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:60},async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor:verifyLiveAuth,timestamp:()=>FieldValue.serverTimestamp()});}catch(e){throw new HttpsError('failed-precondition',e.message==='report_alert_conflict'?e.message:'report_alert_failed');}});
