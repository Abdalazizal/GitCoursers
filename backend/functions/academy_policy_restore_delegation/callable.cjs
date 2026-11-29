'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https'),{getAuth}=require('firebase-admin/auth'),{getFirestore,FieldValue}=require('firebase-admin/firestore'),{verifyLiveAuth}=require('../academy_foundation_live_auth.cjs'),S=require('./store.cjs');
const options={region:'us-central1',enforceAppCheck:true,maxInstances:3,timeoutSeconds:120};
function route(run){return onCall(options,async req=>{try{return await run({db:getFirestore(),auth:req.auth,input:req.data,verifyActor:verifyLiveAuth,lookupUser:uid=>getAuth().getUser(uid),timestamp:()=>FieldValue.serverTimestamp()});}catch(e){throw new HttpsError(/conflict/.test(e.message)?'aborted':'permission-denied','policy_restore_delegation_unavailable');}});}
exports.foundationPolicyRestoreDelegation=route(S.manage);
exports.academyOwnPolicyRestoreDelegation=route(o=>S.own(o));
exports.academyExecutePolicyRestoreDelegation=route(o=>S.own({...o,execute:true}));
exports.foundationPolicyRestoreDirectory=route(require('./directory.cjs').run);
exports.foundationPolicyRestoreHistory=route(require('./history.cjs').run);
exports.academyOwnPolicyRestoreHistory=route(o=>require('./history.cjs').run({...o,own:true}));
