'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError} = require('firebase-functions/v2/https');
const {getFirestore,FieldValue} = require('firebase-admin/firestore');
const {saveCatalogDraft,decideCatalog}=require('./academy_workflow_transaction.cjs');
const db=getFirestore();
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10};
function fail(err) {
  const code=String(err.message||err);
  if (['permission_denied','unauthenticated_or_wrong_institution','separation_of_duties'].includes(code))
    throw new HttpsError('permission-denied',code);
  if (code==='revision_conflict') throw new HttpsError('aborted',code);
  throw new HttpsError('failed-precondition',code);
}
exports.academySaveDraft=onCall(OPTIONS,async request=>{
  try {await requireInstitutionSession(request.auth);return await saveCatalogDraft({db,auth:request.auth,input:request.data||{},
    serverTimestamp:()=>FieldValue.serverTimestamp()});}
  catch(err){fail(err);}
});
exports.academyReview=onCall(OPTIONS,async request=>{
  try {await requireInstitutionSession(request.auth);return await decideCatalog({db,auth:request.auth,input:request.data||{},
    serverTimestamp:()=>FieldValue.serverTimestamp()});}
  catch(err){fail(err);}
});
