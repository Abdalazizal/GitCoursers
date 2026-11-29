'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {run}=require('./academy_backfill_cleanup_service.cjs');
exports.foundationBackfillPlanCleanup=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120},async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor:verifyLiveAuth,timestamp:()=>FieldValue.serverTimestamp()});}catch(_){throw new HttpsError('failed-precondition','backfill_cleanup_unavailable');}});
