'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_completion_certificate.cjs');
function call(fn,root=false){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:120},async req=>{try{if(!root)assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,req.data?.institutionId);else await verifyLiveAuth(req.auth);return await fn({db:getFirestore(),auth:req.auth,input:req.data,timestamp:()=>FieldValue.serverTimestamp()});}catch(e){const msg=String(e?.message||'');throw new HttpsError(msg==='permission_denied'||msg.startsWith('foundation_')?'permission-denied':'failed-precondition',/^(invalid_certificate_|certificate_)[a-z_]+$/.test(msg)?msg:'certificate_operation_failed');}});}
exports.academyIssueCompletionCertificate=call(C.issue);
exports.academyVerifyCompletionCertificate=call(args=>C.verify({...args,lookupOwner:lookupGrantStudent}));
exports.academyListCompletionCertificates=call(C.list);
exports.foundationRevokeCompletionCertificate=call(C.revoke,true);
exports.foundationInspectCompletionCertificate=call(C.inspect,true);
const Registry=require('./academy_completion_certificate_registry.cjs');
exports.academyCreateCertificateGrant=call(Registry.createGrant);
exports.academyVerifyCertificateGrant=call(args=>Registry.verifyGrant({...args,lookupOwner:lookupGrantStudent}));
exports.academyListCertificateGrants=call(Registry.listGrants);
exports.academyRevokeCertificateGrant=call(Registry.revokeGrant);
exports.academyRevokeAllCertificateGrants=call(Registry.revokeAll);
exports.foundationCertificateRegistry=call(Registry.registry,true);
exports.foundationCertificateHistory=call(Registry.history,true);

exports.foundationCleanupCertificateGrants=call(Registry.manualCleanup,true);
const {onSchedule}=require('firebase-functions/v2/scheduler');
exports.academyCleanupExpiredCertificateGrants=onSchedule({region:'us-central1',schedule:'every 60 minutes',maxInstances:1,timeoutSeconds:300},async()=>{const report=await Registry.sweep({db:getFirestore()});console.info('certificate_grants_cleanup',report);if(report.failed)throw Error('certificate_grants_cleanup_partial');});

const SharePolicy=require('./academy_certificate_share_policy.cjs');
exports.foundationGetCertificateSharePolicy=call(args=>SharePolicy.read({...args,admin:true}),true);
exports.foundationSaveCertificateSharePolicy=call(SharePolicy.save,true);
exports.foundationCertificateSharePolicyHistory=call(SharePolicy.history,true);
exports.academyGetCertificateSharePolicy=call(SharePolicy.read);

const lookupGrantStudent=async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')return null;throw e;}};
exports.foundationInspectCertificateGrantControl=call(args=>Registry.adminControl({...args,lookupStudent:lookupGrantStudent}),true);
exports.foundationRevokeStudentCertificateGrants=call(args=>Registry.adminControl({...args,lookupStudent:lookupGrantStudent,revoke:true}),true);

exports.foundationCertificateEmergency=call(require('./academy_certificate_emergency.cjs').run,true);
