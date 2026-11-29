'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const T=require('./academy_units_transaction.cjs');
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10};
const db=getFirestore();
function fail(error){
  const value=String(error.message||error);
  const code=['permission_denied','unauthenticated_or_wrong_institution',
    'separation_of_duties'].includes(value)?'permission-denied':
    value==='revision_conflict'||value==='unit_course_changed'?'aborted':'failed-precondition';
  throw new HttpsError(code,value);
}
exports.academyUnitPropose=onCall(OPTIONS,async request=>{
  try {await requireInstitutionSession(request.auth);return await T.proposeUnitPlan({db,auth:request.auth,input:request.data||{},
    serverTimestamp:()=>FieldValue.serverTimestamp()});}catch(e){fail(e);}
});
exports.academyUnitDecide=onCall(OPTIONS,async request=>{
  try {await requireInstitutionSession(request.auth);return await T.decideUnitPlan({db,auth:request.auth,input:request.data||{},
    serverTimestamp:()=>FieldValue.serverTimestamp()});}catch(e){fail(e);}
});
