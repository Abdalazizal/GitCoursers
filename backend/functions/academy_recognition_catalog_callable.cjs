'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_recognition_catalog.cjs');
function call(fn,student=false){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{try{if(student)assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,req.data?.institutionId);else await verifyLiveAuth(req.auth);return await fn({db:getFirestore(),auth:req.auth,input:req.data,timestamp:()=>FieldValue.serverTimestamp(),lookupUsers:async ids=>(await getAuth().getUsers(ids.map(uid=>({uid})))).users});}catch(e){const message=String(e?.message||'');throw new HttpsError(message==='permission_denied'||message.startsWith('foundation_')?'permission-denied':'failed-precondition',/^invalid_(recognition_|wallet_extended_audit_)[a-z_]+$/.test(message)?message:'recognition_operation_failed');}});}
exports.foundationGetRecognitionCatalog=call(C.getCatalog);
exports.foundationSaveRecognitionCatalog=call(C.saveCatalog);
exports.foundationRecognitionCatalogHistory=call(C.history);
exports.academyRecognitionView=call(C.studentView,true);
exports.academyRecognitionPublish=call(C.publish,true);
exports.academyRecognitionBoard=call(C.board,true);
const B=require('./academy_recognition_backup.cjs');
exports.foundationCreateRecognitionBackup=call(B.create);
exports.foundationListRecognitionBackups=call(B.list);
exports.foundationPreviewRecognitionBackup=call(B.preview);
exports.foundationRestoreRecognitionBackup=call(B.restore);
const Awards=require('./academy_recognition_awards.cjs');
exports.academyClaimPermanentBadges=call(Awards.claim,true);
exports.academyListPermanentBadges=call(Awards.list,true);

exports.foundationListPermanentBadges=call(args=>Awards.list({...args,admin:true}));
// Old clients cannot bypass the new independent approval workflow.
exports.foundationRevokePermanentBadge=call(async ({auth})=>{require('./academy_foundation_admin_logic.cjs').assertRoot(auth);throw Error('invalid_recognition_independent_approval_required');});
const Workflow=require('./academy_award_revocation_workflow.cjs');
exports.foundationRequestBadgeRevocation=call(Workflow.request);
exports.foundationListBadgeRevocations=call(Workflow.list);
exports.foundationDecideBadgeRevocation=call(Workflow.decide);
exports.foundationBadgeRevocationHistory=call(Workflow.history);
const InstitutionPolicy=require('./academy_institution_participation_policy.cjs');
exports.foundationGetInstitutionParticipationPolicy=call(InstitutionPolicy.read);
exports.foundationSaveInstitutionParticipationPolicy=call(InstitutionPolicy.save);
exports.foundationInstitutionParticipationHistory=call(InstitutionPolicy.history);
const Bundle=require('./academy_institution_policy_bundle.cjs');
exports.foundationCreateInstitutionPolicyBundle=call(Bundle.create);
exports.foundationListInstitutionPolicyBundles=call(Bundle.list);
exports.foundationPreviewInstitutionPolicyBundle=call(Bundle.preview);
exports.foundationRestoreInstitutionPolicyBundle=call(o=>Bundle.restore({...o,verifyActor:verifyLiveAuth}));
exports.foundationRegisterPortablePolicyBundle=call(require('./academy_policy_portable_backup.cjs').register);

exports.foundationExpireBadgeRevocations=call(Workflow.manualExpire);
exports.academyExpireBadgeRevocations=require('firebase-functions/v2/scheduler').onSchedule({region:'us-central1',schedule:'every 60 minutes',maxInstances:1,timeoutSeconds:300},async()=>{const r=await Workflow.sweep({db:getFirestore(),timestamp:()=>FieldValue.serverTimestamp()});console.info('award_revocation_expiry',r);if(r.failed)throw Error('award_revocation_expiry_partial');});

exports.foundationRecognitionBoardEmergency=call(require('./academy_recognition_board_emergency.cjs').run);
