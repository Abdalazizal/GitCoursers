'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https'),{onSchedule}=require('firebase-functions/v2/scheduler'),{getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyActor}=require('./academy_recommendation_identity.cjs'),{verifyLiveAuth}=require('./academy_foundation_live_auth.cjs'),S=require('./academy_recommendation_archive_service.cjs'),C=require('./academy_recommendation_archive_cleanup.cjs');
const safe=new Set(['recommendation_archive_limit','recommendation_archive_conflict','recommendation_archive_not_ready']);
const wrap=(fn,verify)=>onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120},async req=>{try{return await fn({db:getFirestore(),auth:req.auth,input:req.data,verifyActor:verify,timestamp:()=>FieldValue.serverTimestamp()});}catch(e){throw new HttpsError('failed-precondition',safe.has(e.message)?e.message:'recommendation_archive_failed');}});
exports.academyRecommendationArchive=wrap(S.run,verifyActor);
exports.foundationCleanupRecommendationArchive=wrap(C.manual,verifyLiveAuth);
exports.academyRecommendationArchiveCleanup=onSchedule({region:'us-central1',schedule:'every 60 minutes',timeZone:'UTC',timeoutSeconds:300,maxInstances:1},async()=>console.log('recommendation_archive_cleanup',JSON.stringify(await C.sweep({db:getFirestore()}))));
exports.foundationRecommendationArchiveStatus=wrap(require('./academy_recommendation_archive_status.cjs').run,verifyLiveAuth);
