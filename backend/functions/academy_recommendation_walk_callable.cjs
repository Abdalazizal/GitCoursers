'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https'),{getFirestore}=require('firebase-admin/firestore');
const {verifyActor}=require('./academy_recommendation_identity.cjs'),{run}=require('./academy_recommendation_walk_service.cjs');
exports.academyRecommendationWalk=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:180},async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor});}catch(e){throw new HttpsError('failed-precondition',['walk_conflict','walk_stale','recommendation_policy_paused','recommendation_daily_limit'].includes(e.message)?e.message:'recommendation_walk_unavailable');}});
