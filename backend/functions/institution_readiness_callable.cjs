'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const C=require('./institution_readiness/contract.cjs'),R=require('./institution_readiness/read.cjs');
exports.foundationInstitutionReadiness=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120},async req=>{try{assertRoot(req.auth);await verifyLiveAuth(req.auth);if(!C.exact(req.data,['institutionId']))throw Error('readiness_invalid_request');const snapshot=await R.read({db:getFirestore(),institutionId:req.data.institutionId});await verifyLiveAuth(req.auth);return {institutionId:snapshot.institutionId,scope:'academic_structure_metadata_only',...snapshot.summary,dependencyPlan:require('./institution_migration_plan/summary.cjs').summarize(snapshot.data)};}catch(e){const code=String(e.message||'');if(code.startsWith('foundation_'))throw new HttpsError('permission-denied','readiness_denied');if(/^readiness_[a-z_]+$/.test(code))throw new HttpsError('failed-precondition',code);throw new HttpsError('internal','readiness_unavailable');}});
