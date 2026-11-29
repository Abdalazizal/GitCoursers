'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {run}=require('./academy_enterprise_report_service.cjs');
exports.foundationEnterpriseReport=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120},async req=>{try{await verifyLiveAuth(req.auth);const result=await run({db:getFirestore(),auth:req.auth,input:req.data});await verifyLiveAuth(req.auth);return result;}catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')?'permission-denied':'failed-precondition','enterprise_report_failed');}});
