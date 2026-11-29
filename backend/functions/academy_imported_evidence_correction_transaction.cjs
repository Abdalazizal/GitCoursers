'use strict';
const P=require('./academy_external_provenance_logic.cjs');
const L=require('./academy_internal_results_logic.cjs');
const O=require('./academy_internal_results_transaction.cjs');
const E=require('./academy_verified_evidence.cjs');
const C=require('./academy_imported_evidence_correction_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,128}_e_[a-f0-9]{40}$/;
function paths(db,institutionId,evidenceDocumentId){
  if(!/^[A-Za-z0-9_-]{3,80}$/.test(institutionId||'')||
    !ID.test(evidenceDocumentId||''))throw new Error('invalid_academic_correction_id');
  const root=db.collection('institutions').doc(institutionId);
  return {root,original:root.collection('academy_evidence').doc(evidenceDocumentId),
    correction:root.collection('academy_evidence_amendments').doc(evidenceDocumentId),
    audit:root.collection('academy_evidence_amendment_audit'),
    events:root.collection('academy_evidence_amendment_event_keys')};
}
function auditRef(p,rev){return p.audit.doc(`${p.correction.id}_r${rev}`);}
function validateInput(input,keys){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    Object.keys(input).some(k=>!keys.includes(k))||
    !Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<0||
    input.expectedRevision>1000)
    throw new Error('invalid_academic_correction_request');
  return input;
}
async function readSource(tx,db,p){
  const snap=await tx.get(p.original);
  if(!snap.exists)throw new Error('academic_evidence_not_found');
  const original=snap.data();
  if(!/^imp_[a-f0-9]{64}$/.test(original.auditReceiptId||''))
    throw new Error('academic_evidence_origin_invalid');
  const receipt=await tx.get(db.collection('official_import_audit').doc(original.auditReceiptId));
  E.assertEvidenceProvenance({institutionId:original.institutionId,
    documentId:p.original.id,row:original,
    receipt:receipt.exists?receipt.data():null});
  return original;
}
async function assertPrior(tx,p,before,original,manifest,now){
  if(!before)return;
  if(before.schemaVersion!==1||before.institutionId!==original.institutionId||
    before.evidenceDocumentId!==p.original.id||
    !Number.isSafeInteger(before.revision)||before.revision<1||
    before.revision>1000)throw new Error('academic_correction_audit_invalid');
  const last=await tx.get(auditRef(p,before.revision));
  if(!last.exists)throw new Error('academic_correction_audit_invalid');
  const event=last.data(),{digest,...body}=event;
  if(digest!==C.fingerprint(body)||digest!==before.auditDigest||
    event.revision!==before.revision||event.stateDigest!==C.stateDigest(before))
    throw new Error('academic_correction_audit_invalid');
  if(before.current){
    const approval=await tx.get(auditRef(p,before.current.revision));
    C.verifyApproval({original,row:before,
      audit:approval.exists?approval.data():null,manifest,now});
  }
}
async function propose({db,auth,input,student,manifest,
  now=()=>new Date().toISOString(),serverTimestamp=()=>new Date().toISOString()}){
  validateInput(input,['institutionId','evidenceDocumentId','envelope','expectedRevision']);
  L.assertOfficialActor(auth,input.institutionId,'edit');
  const checked=C.verifyEnvelope(input.envelope,manifest,now());
  const s=checked.statement;
  if(input.evidenceDocumentId!==s.evidenceDocumentId||
    input.institutionId!==s.institutionId)
    throw new Error('academic_correction_target_mismatch');
  L.assertStudent(student,s.studentUid,s.institutionId);
  const p=paths(db,input.institutionId,input.evidenceDocumentId);
  return db.runTransaction(async tx=>{
    const original=await readSource(tx,db,p);
    const fieldId=await O.publishedParent(tx,p.root,s.institutionId,s.disciplineId);
    if(fieldId!==original.fieldId)throw new Error('academic_correction_catalog_changed');
    const snap=await tx.get(p.correction),before=snap.exists?snap.data():null;
    await assertPrior(tx,p,before,original,manifest,now());
    if(before?.status==='submitted')throw new Error('academic_correction_under_review');
    if((before?.revision||0)!==input.expectedRevision)
      throw new Error('revision_conflict');
    const record=C.validateTarget(s,original,before);
    const next={schemaVersion:1,institutionId:s.institutionId,
      evidenceDocumentId:s.evidenceDocumentId,revision:input.expectedRevision+1,
      status:'submitted',pending:{envelope:input.envelope,record,
        proposedBy:auth.uid},current:before?.current||null,
      approvalAuditDigest:before?.approvalAuditDigest||null};
    const audit=C.auditEvent('propose',auth.uid,before,next,now());
    tx.set(p.correction,{...next,auditDigest:audit.digest,
      updatedAt:serverTimestamp()});
    tx.create(auditRef(p,next.revision),audit);
    return {revision:next.revision,status:next.status};
  });
}
async function decide({db,auth,input,student,manifest,
  now=()=>new Date().toISOString(),serverTimestamp=()=>new Date().toISOString()}){
  validateInput(input,['institutionId','evidenceDocumentId','action','expectedRevision']);
  L.assertOfficialActor(auth,input.institutionId,'review');
  if(!['approve','reject'].includes(input.action))
    throw new Error('invalid_academic_correction_request');
  const p=paths(db,input.institutionId,input.evidenceDocumentId);
  return db.runTransaction(async tx=>{
    const snap=await tx.get(p.correction);
    if(!snap.exists)throw new Error('academic_correction_not_found');
    const before=snap.data();
    if(before.status!=='submitted'||!before.pending||
      before.revision!==input.expectedRevision)
      throw new Error('revision_conflict');
    const s=before.pending.envelope?.statement;
    if(!s||s.institutionId!==input.institutionId||
      s.evidenceDocumentId!==input.evidenceDocumentId)
      throw new Error('academic_correction_target_mismatch');
    if(before.pending.proposedBy===auth.uid)
      throw new Error('separation_of_duties');
    const original=await readSource(tx,db,p);
    await assertPrior(tx,p,before,original,manifest,now());
    const field=await O.publishedParent(tx,p.root,s.institutionId,s.disciplineId);
    if(field!==original.fieldId)throw new Error('academic_correction_catalog_changed');
    const checked=C.verifyEnvelope(before.pending.envelope,manifest,now());
    C.validateTarget(checked.statement,original,before);
    let eventRef=null;
    if(input.action==='approve'){
      L.assertStudent(student,s.studentUid,s.institutionId);
      eventRef=p.events.doc(P.keyFor(s.sourceSystem,s.keyId,s.eventId));
      if((await tx.get(eventRef)).exists)
        throw new Error('academic_correction_event_replayed');
    }
    const revision=before.revision+1;
    const current=input.action==='approve'?{
      envelope:before.pending.envelope,record:before.pending.record,
      revision,approvedBy:auth.uid,proposedBy:before.pending.proposedBy,
      approvedAt:now(),
    }:before.current;
    const next={...before,revision,current,pending:null,
      status:input.action==='approve'?
        (current.record?'approved':'revoked'):'rejected'};
    const audit=C.auditEvent(input.action,auth.uid,before,next,now());
    tx.set(p.correction,{...next,auditDigest:audit.digest,
      approvalAuditDigest:input.action==='approve'?audit.digest:
        before.approvalAuditDigest,updatedAt:serverTimestamp()});
    tx.create(auditRef(p,revision),audit);
    if(eventRef)tx.create(eventRef,{institutionId:s.institutionId,
      evidenceDocumentId:s.evidenceDocumentId,sourceSystem:s.sourceSystem,
      keyId:s.keyId,eventId:s.eventId,signatureDigest:checked.digest,
      approvalRevision:revision,approvedBy:auth.uid});
    return {revision,status:next.status};
  });
}
module.exports={paths,auditRef,validateInput,readSource,assertPrior,propose,decide};
