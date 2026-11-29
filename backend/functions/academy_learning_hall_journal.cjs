'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {runLearningHallJournal}=require('./academy_learning_hall_journal_transaction.cjs');
exports.academyLearningHallJournal=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const identity=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,identity);
    assertTrustedIdentity(identity,request.auth,request.data?.institutionId);
    return await runLearningHallJournal({db:getFirestore(),auth:request.auth,input:request.data||{}});
  }catch(err){
    const message=String(err?.message||'learning_hall_failed');
    const denied=/permission_denied|admission_required|enrollment_required|prerequisite_not_completed|not_published/.test(message);
    throw new HttpsError(denied?'permission-denied':'failed-precondition',
      /^[a-z][a-z0-9_]+$/.test(message)?message:'learning_hall_failed');
  }
});
