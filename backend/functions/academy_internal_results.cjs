'use strict';
const {txAll}=require('./tx_all.cjs');
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {assertOfficialActor,assertAuditChain}=require('./academy_internal_results_logic.cjs');
const {saveOfficialDraft,decideOfficial,officialReadScope}=
  require('./academy_internal_results_transaction.cjs');
const db=getFirestore();
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:30};
const SAFE_ID=/^[A-Za-z0-9_-]{1,120}$/;
function rootFor(id) {
  if(!/^[A-Za-z0-9_-]{3,80}$/.test(id||'')) throw new Error('invalid_institution');
  return db.collection('institutions').doc(id);
}
function errorAsHttps(err) {
  const message=String(err?.message||err);
  if(['permission_denied','unauthenticated_or_wrong_institution','separation_of_duties',
    'unverified_student'].includes(message)) throw new HttpsError('permission-denied',message);
  if(message==='revision_conflict') throw new HttpsError('aborted',message);
  if(message==='not_found') throw new HttpsError('not-found',message);
  if(err instanceof HttpsError) throw err;
  throw new HttpsError('failed-precondition',message.startsWith('Firebase')?
    'Institutional source unavailable':message);
}
async function currentActor(request,institutionId,operation) {
  const uid=assertOfficialActor(request.auth,institutionId,operation);
  // Token claims alone may predate suspension or role revocation.
  let user;
  try {user=await getAuth().getUser(uid);}
  catch (_) {throw new Error('permission_denied');}
  checkInstitutionSession(request.auth,user);
  if(user.disabled || !user.emailVerified ||
    user.customClaims?.institutionId!==institutionId ||
    user.customClaims?.role!==request.auth.token.role) throw new Error('permission_denied');
  return uid;
}
exports.academyOfficialSaveDraft=onCall(OPTIONS,async request=>{
  try {
    const input=request.data||{};
    await currentActor(request,input.institutionId,'edit');
    if(!SAFE_ID.test(input.recordId||'') ||
      typeof input.studentUid!=='string') throw new Error('invalid_result_payload');
    let student=null;
    if(input.mode!=='revoke'){
      try {student=await getAuth().getUser(input.studentUid);}
      catch (_) {throw new Error('unverified_student');}
    }
    return await saveOfficialDraft({db,auth:request.auth,input,student,
      serverTimestamp:()=>FieldValue.serverTimestamp(),now:()=>new Date().toISOString()});
  }catch(err){errorAsHttps(err);}
});
exports.academyOfficialDecision=onCall(OPTIONS,async request=>{
  try {
    const input=request.data||{};
    if(!SAFE_ID.test(input.recordId||'')) throw new Error('invalid_result_payload');
    await currentActor(request,input.institutionId,input.action==='submit'?'edit':'review');
    let student;
    if(input.action==='approve') {
      const snap=await rootFor(input.institutionId).collection('academy_official_results')
        .doc(input.recordId).get();
      if(!snap.exists)throw new Error('not_found');
      if(snap.data().pending?.mode!=='revoke'){
        try {student=await getAuth().getUser(snap.data().studentUid);}
        catch (_) {throw new Error('unverified_student');}
      }
    }
    return await decideOfficial({db,auth:request.auth,input,student,
      serverTimestamp:()=>FieldValue.serverTimestamp(),now:()=>new Date().toISOString()});
  }catch(err){errorAsHttps(err);}
});
exports.academyOfficialQueue=onCall(OPTIONS,async request=>{
  try {
    const input=request.data||{};
    if(Object.keys(input).some(k=>k!=='institutionId')) throw new Error('invalid_argument');
    const uid=await currentActor(request,input.institutionId,'edit');
    const role=request.auth.token.role;
    const root=rootFor(input.institutionId);
    const coll=root.collection('academy_official_results');
    const q=role==='admin'?coll.where('workflowStatus','==','submitted'):
      coll.where('lastEditorUid','==',uid);
    return await db.runTransaction(async tx=>{
      const snap=await tx.get(q.limit(51));
      if(snap.size>50) throw new HttpsError('resource-exhausted',
        'Review queue exceeds safe page; open the examination desk or use the result ID');
      const allowed=officialReadScope(tx,root,request.auth);
      const rows=await txAll(snap.docs.map(async doc=>
        await allowed(doc.data())?{...doc.data(),recordId:doc.id}:null));
      return {institutionId:input.institutionId,records:rows.filter(Boolean),asOf:new Date().toISOString()};
    });
  }catch(err){errorAsHttps(err);}
});
exports.academyOfficialGet=onCall(OPTIONS,async request=>{
  try {
    const input=request.data||{};
    await currentActor(request,input.institutionId,'edit');
    if(!SAFE_ID.test(input.recordId||'') ||
      Object.keys(input).some(k=>!['institutionId','recordId'].includes(k)))
      throw new Error('invalid_argument');
    const root=rootFor(input.institutionId);
    return await db.runTransaction(async tx=>{
      const doc=await tx.get(root.collection('academy_official_results').doc(input.recordId));
      if(!doc.exists)throw new Error('not_found');
      if(!await officialReadScope(tx,root,request.auth)(doc.data()))throw new Error('permission_denied');
      return {...doc.data(),recordId:doc.id};
    });
  }catch(err){errorAsHttps(err);}
});
exports.academyOfficialHistory=onCall(OPTIONS,async request=>{
  try {
    const input=request.data||{};
    await currentActor(request,input.institutionId,'edit');
    if(!SAFE_ID.test(input.recordId||'') ||
      Object.keys(input).some(k=>!['institutionId','recordId'].includes(k)))
      throw new Error('invalid_argument');
    const root=rootFor(input.institutionId);
    const ref=root.collection('academy_official_results').doc(input.recordId);
    return await db.runTransaction(async tx=>{
      const record=await tx.get(ref);
      if(!record.exists)throw new Error('not_found');
      const row=record.data();
      if(!await officialReadScope(tx,root,request.auth)(row))throw new Error('permission_denied');
      const history=await tx.get(root.collection('academy_official_audit')
        .where('recordId','==',input.recordId).limit(151));
      if(history.size>150)throw new HttpsError('resource-exhausted','Audit trail exceeds safe read budget');
      const events=assertAuditChain(row,history.docs.map(doc=>doc.data()));
      return {recordId:input.recordId,institutionId:input.institutionId,events};
    });
  }catch(err){errorAsHttps(err);}
});
