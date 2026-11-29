'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const S=require('./academy_report_schedule_service.cjs'),W=require('./academy_report_schedule_worker.cjs');
const deps=()=>({db:getFirestore(),verifyActor:verifyLiveAuth,timestamp:()=>FieldValue.serverTimestamp()});
exports.foundationReportSchedule=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:60},async req=>{try{return await S.run({...deps(),auth:req.auth,input:req.data});}catch(e){throw new HttpsError('failed-precondition',e.message==='report_schedule_conflict'?'report_schedule_conflict':'report_schedule_failed');}});
exports.foundationReportScheduleWorker=onSchedule({region:'us-central1',schedule:'every 15 minutes',timeZone:'UTC',timeoutSeconds:540,maxInstances:1},async()=>{const stats=await W.tick(deps());console.log('report_schedule_tick',JSON.stringify(stats));});
