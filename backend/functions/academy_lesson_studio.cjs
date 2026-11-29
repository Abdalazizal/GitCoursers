'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_lesson_studio_transaction.cjs');
const Scan=require('./academy_lesson_portfolio_scan.cjs');
const Gate=require('./academy_lesson_access_transaction.cjs');
const Bulk=require('./academy_lesson_bulk_import.cjs');
exports.academyLessonStudio=onCall({region:'us-central1',enforceAppCheck:true,
  timeoutSeconds:60,maxInstances:10},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    const arg={db:getFirestore(),auth:request.auth,input:request.data||{},
      serverTimestamp:()=>FieldValue.serverTimestamp()};
    switch(arg.input.action){
      case 'list':return await T.list(arg);
      case 'detail':return await T.detail(arg);
      case 'portfolio':return await T.portfolio(arg);
      case 'portfolioScan':return await Scan.action(arg);
      case 'bulkImport':return await Bulk.run(arg);
      case 'gatePropose':case 'gateDecide':case 'gateList':return await Gate.run(arg);
      case 'qualityPage':return await T.qualityPage(arg);
      case 'preview':return await T.preview(arg);
      case 'clone':return await T.clone(arg);
      case 'save':return await T.save(arg);
      case 'decide':return await T.decide(arg);
      case 'history':return await T.history(arg);
      case 'impact':return await T.impact(arg);
      case 'versions':return await T.versions(arg);
      case 'versionDetail':return await T.versionDetail(arg);
      case 'restoreVersion':return await T.restoreVersion(arg);
      default:throw Error('invalid_lesson_studio_action');
    }
  }catch(e){const msg=String(e?.message||'lesson_studio_failed');
    throw new HttpsError(['permission_denied','unauthenticated_or_wrong_institution','department_permission_denied'].includes(msg)
      ?'permission-denied':msg==='revision_conflict'?'aborted':'failed-precondition',
      /^[a-z][a-z_]+$/.test(msg)?msg:'lesson_studio_failed');
  }
});
