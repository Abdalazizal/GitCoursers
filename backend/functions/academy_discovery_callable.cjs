'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {verifyActor}=require('./academy_recommendation_identity.cjs');
const {run}=require('./academy_discovery_service.cjs');
exports.academyDiscoverLearningDirectory=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:120},async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor});}catch(e){throw new HttpsError('failed-precondition','learning_directory_unavailable');}});
