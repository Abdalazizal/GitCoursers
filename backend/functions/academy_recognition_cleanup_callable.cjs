'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const C=require('./academy_recognition_cleanup.cjs');
exports.foundationCleanupRecognitionBoard=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:2,timeoutSeconds:120},async req=>{try{await verifyLiveAuth(req.auth);return await C.manual({db:getFirestore(),auth:req.auth,input:req.data});}catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','recognition_cleanup_failed');}});
exports.academyCleanupExpiredRecognitionBoard=onSchedule({region:'us-central1',schedule:'every 60 minutes',maxInstances:1,timeoutSeconds:300},async()=>{const report=await C.sweep({db:getFirestore()});console.info('recognition_board_cleanup',report);if(report.failed)throw Error('recognition_cleanup_partial');});
