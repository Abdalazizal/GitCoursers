'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_week_control_transaction.cjs');
exports.academyWeekControl=onCall({region:'us-central1',enforceAppCheck:true,
  timeoutSeconds:60,maxInstances:10},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    const args={db:getFirestore(),auth:request.auth,input:request.data||{},
      serverTimestamp:()=>FieldValue.serverTimestamp()};
    switch(request.data?.action){
      case 'propose':return await T.propose(args);
      case 'approve':case 'reject':case 'cancel':return await T.decide(args);
      case 'list':return await T.list(args);
      case 'student':return await T.student(args);
      case 'detail':return await T.detail(args);
      case 'report':return await T.report(args);
      case 'portfolio':return await T.portfolio(args);
      case 'history':return await T.history(args);
      default:throw Error('invalid_week_action');
    }
  }catch(e){const message=String(e?.message||'week_control_failed');
    const code=['permission_denied','separation_of_duties','unauthenticated_or_wrong_institution'].includes(message)
      ?'permission-denied':message.includes('conflict')?'aborted':'failed-precondition';
    throw new HttpsError(code,/^[a-z][a-z_]+$/.test(message)?message:'week_control_failed');
  }
});
