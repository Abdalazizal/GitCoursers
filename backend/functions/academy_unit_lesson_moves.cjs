'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_unit_lesson_moves_transaction.cjs');
exports.academyUnitLessonMove=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    const args={db:getFirestore(),input:request.data||{},auth:request.auth,
      serverTimestamp:()=>FieldValue.serverTimestamp()};
    switch(request.data?.action){
      case 'propose':return await T.propose(args);
      case 'approve':case 'reject':case 'cancel':return await T.decide(args);
      case 'list':return await T.list(args);
      default:throw Error('invalid_unit_move');
    }
  }catch(error){
    const message=String(error?.message||'unit_move_failed');
    const code=['permission_denied','unauthenticated_or_wrong_institution',
      'separation_of_duties'].includes(message)?'permission-denied':
      ['revision_conflict','unit_move_stale'].includes(message)?'aborted':
      'failed-precondition';
    throw new HttpsError(code,/^[a-z][a-z_]+$/.test(message)?message:'unit_move_failed');
  }
});
