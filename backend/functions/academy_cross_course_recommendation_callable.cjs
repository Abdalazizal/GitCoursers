'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {verifyActor}=require('./academy_recommendation_identity.cjs');
const {run}=require('./academy_cross_course_recommendation_service.cjs');
exports.academyCrossCourseRecommendations=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:180},async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor});}catch(e){throw new HttpsError(String(e?.message).startsWith('foundation_')||e?.message==='permission_denied'?'permission-denied':'failed-precondition','cross_course_recommendations_failed');}});
