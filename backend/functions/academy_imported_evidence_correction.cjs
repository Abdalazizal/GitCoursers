'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const L=require('./academy_internal_results_logic.cjs');
const E=require('./academy_verified_evidence.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const C=require('./academy_imported_evidence_correction_logic.cjs');
const T=require('./academy_imported_evidence_correction_transaction.cjs');
const db=getFirestore();
const OPT={region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:30};

async function actor(request,institutionId,operation){
  const uid=L.assertOfficialActor(request.auth,institutionId,operation);
  let user;
  try{user=await getAuth().getUser(uid);}catch(_){throw new Error('permission_denied');}
  checkInstitutionSession(request.auth,user);
  if(user.disabled||!user.emailVerified||
    user.customClaims?.institutionId!==institutionId||
    user.customClaims?.role!==request.auth.token.role)throw new Error('permission_denied');
  return uid;
}
async function student(uid){
  if(typeof uid!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(uid||''))
    throw new Error('unverified_student');
  try{return await getAuth().getUser(uid);}catch(_){throw new Error('unverified_student');}
}
function manifest(){return C.readManifest(process.env.SHCA_ACADEMIC_CORRECTION_TRUST_MANIFEST||'[]');}
function translate(err){
  if(err instanceof HttpsError)throw err;
  const m=String(err?.message||'');
  if(['permission_denied','unauthenticated_or_wrong_institution',
    'separation_of_duties','unverified_student'].includes(m))
    throw new HttpsError('permission-denied','Academic correction access denied');
  if(m==='revision_conflict'||m==='academic_correction_under_review'||
    m==='academic_correction_event_replayed'||
    m==='academic_correction_prior_digest_conflict')
    throw new HttpsError('aborted',m);
  if(m==='academic_evidence_not_found'||m==='academic_correction_not_found')
    throw new HttpsError('not-found','Academic evidence not found');
  if(m.startsWith('invalid_academic_correction_'))
    throw new HttpsError('invalid-argument','Invalid academic correction request');
  throw new HttpsError('failed-precondition',
    'Institutional correction source, signature or audit could not be verified');
}
exports.academyAcademicCorrectionPropose=onCall(OPT,async request=>{
  try{
    const input=request.data||{};
    await actor(request,input.institutionId,'edit');
    T.validateInput(input,['institutionId','evidenceDocumentId','envelope','expectedRevision']);
    const trusted=manifest();
    const checked=C.verifyEnvelope(input.envelope,trusted,new Date().toISOString());
    const sourceStudent=await student(checked.statement.studentUid);
    return await T.propose({db,auth:request.auth,input,student:sourceStudent,
      manifest:trusted,now:()=>new Date().toISOString(),
      serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(err){translate(err);}
});
exports.academyAcademicCorrectionDecision=onCall(OPT,async request=>{
  try{
    const input=request.data||{};
    await actor(request,input.institutionId,'review');
    T.validateInput(input,['institutionId','evidenceDocumentId','action','expectedRevision']);
    if(!['approve','reject'].includes(input.action))
      throw new Error('invalid_academic_correction_request');
    const p=T.paths(db,input.institutionId,input.evidenceDocumentId);
    const pending=await p.correction.get();
    if(!pending.exists)throw new Error('academic_correction_not_found');
    const sourceStudent=input.action==='approve'?
      await student(pending.data()?.pending?.envelope?.statement?.studentUid):null;
    return await T.decide({db,auth:request.auth,input,student:sourceStudent,
      manifest:manifest(),now:()=>new Date().toISOString(),
      serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(err){translate(err);}
});
exports.academyAcademicCorrectionQueue=onCall(OPT,async request=>{
  try{
    const input=request.data||{};
    await actor(request,input.institutionId,'review');
    if(Object.keys(input).length!==1||!Object.hasOwn(input,'institutionId'))
      throw new Error('invalid_academic_correction_request');
    const p=T.paths(db,input.institutionId,'student_e_'+('0'.repeat(40)));
    const snap=await p.root.collection('academy_evidence_amendments')
      .where('status','==','submitted').limit(51).get();
    if(snap.size>50)throw new HttpsError('resource-exhausted',
      'Academic correction queue exceeds safe review budget');
    const records=snap.docs.map(doc=>{
      const r=doc.data(),s=r.pending?.envelope?.statement;
      if(!s||r.institutionId!==input.institutionId||
        r.evidenceDocumentId!==doc.id||s.evidenceDocumentId!==doc.id)
        throw new Error('academic_correction_audit_invalid');
      return {evidenceDocumentId:doc.id,revision:r.revision,status:r.status,
        proposedBy:r.pending.proposedBy,studentUid:s.studentUid,
        disciplineId:s.disciplineId,kind:s.kind,sourceSystem:s.sourceSystem,
        action:s.action,reason:s.reason,correction:r.pending.record,
        signatureKeyId:s.keyId,eventId:s.eventId};
    });
    return {institutionId:input.institutionId,records,asOf:new Date().toISOString()};
  }catch(err){translate(err);}
});
exports.academyAcademicCorrectionGet=onCall(OPT,async request=>{
  try{
    const input=request.data||{};
    const uid=await actor(request,input.institutionId,'edit');
    if(Object.keys(input).length!==2||
      Object.keys(input).some(k=>!['institutionId','evidenceDocumentId'].includes(k)))
      throw new Error('invalid_academic_correction_request');
    const p=T.paths(db,input.institutionId,input.evidenceDocumentId);
    const snap=await p.correction.get();
    if(!snap.exists)throw new Error('academic_correction_not_found');
    const row=snap.data();
    if(row.institutionId!==input.institutionId||
      row.evidenceDocumentId!==input.evidenceDocumentId||
      (request.auth.token.role!=='admin'&&row.pending?.proposedBy!==uid))
      throw new Error('permission_denied');
    const originalSnap=await p.original.get();
    if(!originalSnap.exists)throw new Error('academic_evidence_not_found');
    const original=originalSnap.data();
    const receipt=await db.collection('official_import_audit').doc(original.auditReceiptId).get();
    E.assertEvidenceProvenance({institutionId:input.institutionId,
      documentId:input.evidenceDocumentId,row:original,
      receipt:receipt.exists?receipt.data():null});
    const audit=p.audit;
    const latest=audit.doc(`${input.evidenceDocumentId}_r${row.revision}`).get();
    const approval=row.current?.revision?
      audit.doc(`${input.evidenceDocumentId}_r${row.current.revision}`).get():Promise.resolve(null);
    const s=row.current?.envelope?.statement;
    const marker=s?p.events.doc(P.keyFor(s.sourceSystem,s.keyId,s.eventId)).get():
      Promise.resolve(null);
    const [last,approved,key]=await Promise.all([latest,approval,marker]);
    C.projectEffectiveImported({original,amendment:row,
      latestAudit:last.exists?last.data():null,
      approvalAudit:approved?.exists?approved.data():null,
      eventMarker:key?.exists?key.data():null,
      manifest:manifest(),now:new Date().toISOString()});
    return {evidenceDocumentId:input.evidenceDocumentId,revision:row.revision,
      status:row.status,pending:row.pending?{
        action:row.pending.envelope.statement.action,
        reason:row.pending.envelope.statement.reason,
        proposedBy:row.pending.proposedBy,record:row.pending.record}:null,
      current:row.current?{record:row.current.record,approvedAt:row.current.approvedAt,
        approvedBy:row.current.approvedBy}:null};
  }catch(err){translate(err);}
});
exports.academyAcademicCorrectionHistory=onCall(OPT,async request=>{
  try{
    const input=request.data||{};
    await actor(request,input.institutionId,'review');
    if(Object.keys(input).length!==2||
      Object.keys(input).some(k=>!['institutionId','evidenceDocumentId'].includes(k)))
      throw new Error('invalid_academic_correction_request');
    const p=T.paths(db,input.institutionId,input.evidenceDocumentId);
    const snap=await p.correction.get();
    if(!snap.exists)throw new Error('academic_correction_not_found');
    const row=snap.data();
    if(row.institutionId!==input.institutionId||
      row.evidenceDocumentId!==input.evidenceDocumentId||
      !Number.isInteger(row.revision)||row.revision>150)
      throw new HttpsError('resource-exhausted','Invalid or oversized audit history');
    const events=[];
    for(let first=1;first<=row.revision;first+=20){
      const ids=Array.from({length:Math.min(20,row.revision-first+1)},
        (_,i)=>first+i);
      const snapshots=await Promise.all(ids.map(n=>T.auditRef(p,n).get()));
      for(const event of snapshots)events.push(event.exists?event.data():null);
    }
    C.assertAmendmentChain(row,events);
    return {evidenceDocumentId:input.evidenceDocumentId,
      institutionId:input.institutionId,revision:row.revision,
      events:events.map(event=>({revision:event.revision,action:event.action,
        actorUid:event.actorUid,at:event.at,digest:event.digest,
        previousDigest:event.previousDigest,approvedDigest:event.approvedDigest}))};
  }catch(err){translate(err);}
});
exports.academyAcademicCorrectionSourceStatus=onCall(OPT,async request=>{
  try{
    const input=request.data||{};
    await actor(request,input.institutionId,'review');
    if(Object.keys(input).length!==1||!Object.hasOwn(input,'institutionId'))
      throw new Error('invalid_academic_correction_request');
    const asOf=new Date().toISOString();
    const sources=manifest().filter(p=>p.institutionId===input.institutionId)
      .map(p=>({sourceSystem:p.sourceSystem,keyId:p.keyId,
        authorizationRef:p.authorizationRef,disciplineIds:p.disciplineIds,
        validFrom:p.validFrom,validUntil:p.validUntil,active:p.active,
        accepting:p.active&&p.validFrom<=asOf&&asOf<=p.validUntil}));
    return {institutionId:input.institutionId,configured:sources.length>0,
      sources,asOf};
  }catch(err){translate(err);}
});
