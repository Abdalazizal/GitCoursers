'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https'),{getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyActor}=require('./academy_recommendation_identity.cjs'),{verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const saved=require('./academy_recommendation_saved_service.cjs'),policy=require('./academy_recommendation_policy_service.cjs');
const options={region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:60};
const safe=new Set(['recommendation_saved_conflict','recommendation_saved_active','recommendation_saved_expired','recommendation_policy_conflict']);
const wrap=(fn,verify)=>onCall(options,async req=>{try{return await fn({db:getFirestore(),auth:req.auth,input:req.data,verifyActor:verify,timestamp:()=>FieldValue.serverTimestamp()});}catch(e){throw new HttpsError('failed-precondition',safe.has(e.message)?e.message:'recommendation_request_failed');}});
exports.academySavedRecommendations=wrap(saved.run,verifyActor);
exports.foundationRecommendationPolicy=wrap(policy.run,verifyLiveAuth);

exports.foundationRecommendationPolicyHistory=wrap(require('./academy_recommendation_policy_history.cjs').list,verifyLiveAuth);
