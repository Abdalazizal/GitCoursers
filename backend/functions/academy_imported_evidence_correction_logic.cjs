'use strict';
/** Signed amendments to an already-imported institutional grade/achievement.
 * The original receipt and imported evidence remain immutable. A source-signed
 * proposal needs a separate administrator's approval before analytics change. */
const {createPublicKey,verify}=require('node:crypto');
const P=require('./academy_external_provenance_logic.cjs');
const {recordOfEvidence,evidenceId}=require('./academy_verified_evidence.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const SOURCE=/^[A-Za-z0-9_.-]{3,64}$/;
const EVIDENCE=/^[A-Za-z0-9_-]{1,128}_e_[a-f0-9]{40}$/;
const SHA=/^[a-f0-9]{64}$/;
const B64=/^[A-Za-z0-9_-]{86}$/;
const POLICY=['institutionId','sourceSystem','keyId','authorizationRef',
  'disciplineIds','validFrom','validUntil','publicKeyPem','active'];
const STATEMENT=['schemaVersion','institutionId','studentUid','disciplineId',
  'evidenceDocumentId','sourceSystem','sourceRecordId','kind','keyId',
  'authorizationRef','eventId','action','previousDigest','correction','reason',
  'issuedAt','expiresAt'];
function exact(x,keys){return !!x&&typeof x==='object'&&!Array.isArray(x)&&
  Object.keys(x).length===keys.length&&Object.keys(x).every(k=>keys.includes(k));}
function iso(x){return typeof x==='string'&&
  /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,3})?Z$/.test(x)&&
  Number.isFinite(Date.parse(x))&&
  new Date(x).toISOString().slice(0,19)===x.slice(0,19);}
function validatePolicy(policy){
  if(!exact(policy,POLICY)||!ID.test(policy.institutionId||'')||
    !SOURCE.test(policy.sourceSystem||'')||!SOURCE.test(policy.keyId||'')||
    !/^SHCA-AUTH-[A-Za-z0-9-]{8,80}$/.test(policy.authorizationRef||'')||
    typeof policy.active!=='boolean'||!iso(policy.validFrom)||!iso(policy.validUntil)||
    policy.validFrom>=policy.validUntil||
    !Array.isArray(policy.disciplineIds)||policy.disciplineIds.length<1||
    policy.disciplineIds.length>100||new Set(policy.disciplineIds).size!==policy.disciplineIds.length||
    policy.disciplineIds.some(id=>!ID.test(id))||
    typeof policy.publicKeyPem!=='string'||policy.publicKeyPem.length>1500)
    throw new Error('invalid_academic_correction_policy');
  let key;
  try{key=createPublicKey(policy.publicKeyPem);}catch(_){
    throw new Error('invalid_academic_correction_policy');
  }
  if(key.asymmetricKeyType!=='ed25519')throw new Error('invalid_academic_correction_policy');
  return {...policy,key};
}
function readManifest(raw){
  if(typeof raw!=='string'||raw.length>250000)throw new Error('invalid_academic_correction_policy');
  let policies;
  try{policies=JSON.parse(raw);}catch(_){throw new Error('invalid_academic_correction_policy');}
  if(!Array.isArray(policies)||policies.length>100)
    throw new Error('invalid_academic_correction_policy');
  const unique=new Set();
  for(const policy of policies){
    validatePolicy(policy);
    const id=P.keyFor(policy.institutionId,policy.sourceSystem,policy.keyId);
    if(unique.has(id))throw new Error('duplicate_academic_correction_policy');
    unique.add(id);
  }
  return policies;
}
function selectPolicy(manifest,s){
  if(!Array.isArray(manifest))throw new Error('academic_correction_source_not_trusted');
  const options=manifest.filter(p=>p.institutionId===s.institutionId&&
    p.sourceSystem===s.sourceSystem&&p.keyId===s.keyId);
  if(options.length!==1)throw new Error('academic_correction_source_not_trusted');
  const policy=validatePolicy(options[0]);
  if(!policy.active||!policy.disciplineIds.includes(s.disciplineId)||
    policy.authorizationRef!==s.authorizationRef)
    throw new Error('academic_correction_source_not_trusted');
  return policy;
}
function validStatement(s){
  if(!exact(s,STATEMENT)||s.schemaVersion!==1||!ID.test(s.institutionId||'')||
    !UID.test(s.studentUid||'')||!ID.test(s.disciplineId||'')||
    !EVIDENCE.test(s.evidenceDocumentId||'')||
    !SOURCE.test(s.sourceSystem||'')||!SOURCE.test(s.keyId||'')||
    !/^[A-Za-z0-9_.-]{1,128}$/.test(s.sourceRecordId||'')||
    !['assessment','achievement'].includes(s.kind)||!SOURCE.test(s.eventId||'')||
    !/^SHCA-AUTH-[A-Za-z0-9-]{8,80}$/.test(s.authorizationRef||'')||
    !['correct','revoke'].includes(s.action)||!SHA.test(s.previousDigest||'')||
    typeof s.reason!=='string'||s.reason.trim().length<15||s.reason.length>1000||
    !iso(s.issuedAt)||!iso(s.expiresAt)||s.expiresAt<=s.issuedAt)
    throw new Error('invalid_academic_correction_statement');
  if(s.action==='revoke'){
    if(s.correction!==null)throw new Error('invalid_academic_correction_statement');
  }else{
    const allowed=s.kind==='assessment'?['percent','result']:['status','completedAt'];
    if(!exact(s.correction,allowed))throw new Error('invalid_academic_correction_statement');
    try{recordOfEvidence({kind:s.kind,disciplineId:s.disciplineId,
      sourceSystem:s.sourceSystem,sourceRecordId:s.sourceRecordId,...s.correction});}
    catch(_){throw new Error('invalid_academic_correction_statement');}
  }
  return s;
}
function verifyEnvelope(envelope,manifest,now,{fresh=true}={}){
  if(!exact(envelope,['statement','signature'])||
    typeof envelope.signature!=='string'||!B64.test(envelope.signature)||
    P.canonicalJson(envelope).length>16000)
    throw new Error('invalid_academic_correction_signature');
  const s=validStatement(envelope.statement);
  const policy=selectPolicy(manifest,s);
  const when=Date.parse(now),issued=Date.parse(s.issuedAt),expires=Date.parse(s.expiresAt);
  if(!Number.isFinite(when)||issued<Date.parse(policy.validFrom)||
    issued>Date.parse(policy.validUntil)||when>Date.parse(policy.validUntil)||
    expires-issued>7*86400000||
    (fresh&&(issued-when>5*60000||when>expires)))
    throw new Error('academic_correction_expired');
  const bytes=Buffer.from(envelope.signature,'base64url');
  if(bytes.length!==64||bytes.toString('base64url')!==envelope.signature||
    !verify(null,Buffer.from(P.canonicalJson(s)),policy.key,bytes))
    throw new Error('invalid_academic_correction_signature');
  return {statement:s,policy,digest:P.hash(P.canonicalJson(envelope))};
}
function evidenceProjection(row){
  return recordOfEvidence(Object.fromEntries(
    ['kind','disciplineId','sourceSystem','sourceRecordId','percent','result','status','completedAt']
      .filter(k=>Object.hasOwn(row,k)).map(k=>[k,row[k]])));
}
function fingerprint(record){return P.hash(P.canonicalJson(record));}
function replacement(s){
  return s.action==='revoke'?null:recordOfEvidence({
    kind:s.kind,disciplineId:s.disciplineId,sourceSystem:s.sourceSystem,
    sourceRecordId:s.sourceRecordId,...s.correction});
}
function documentIdFor(original){return `${original.studentUid}_${evidenceId({
  institutionId:original.institutionId,uid:original.studentUid,
  record:evidenceProjection(original)})}`;}
function validateTarget(s,original,prior){
  if(!original||original.institutionId!==s.institutionId||
    original.studentUid!==s.studentUid||original.disciplineId!==s.disciplineId||
    original.sourceSystem!==s.sourceSystem||original.sourceRecordId!==s.sourceRecordId||
    original.kind!==s.kind||s.evidenceDocumentId!==documentIdFor(original))
    throw new Error('academic_correction_target_mismatch');
  if(prior&&(prior.institutionId!==s.institutionId||
    prior.evidenceDocumentId!==s.evidenceDocumentId))
    throw new Error('academic_correction_target_mismatch');
  const current=prior?.current?prior.current.record:evidenceProjection(original);
  if(fingerprint(current)!==s.previousDigest)
    throw new Error('academic_correction_prior_digest_conflict');
  return replacement(s);
}
function auditEvent(action,uid,before,after,at){
  const body={schemaVersion:1,institutionId:after.institutionId,
    evidenceDocumentId:after.evidenceDocumentId,revision:after.revision,
    previousRevision:before?.revision||0,previousDigest:before?.auditDigest||null,
    action,actorUid:uid,at,stateDigest:stateDigest(after),
    approvedDigest:action==='approve'?fingerprint(after.current):null};
  return {...body,digest:fingerprint(body)};
}
function stateDigest(row){
  const {auditDigest,approvalAuditDigest,updatedAt,...state}=row;
  return fingerprint(state);
}
function verifyApproval({original,row,audit,manifest,now}){
  if(!row||!row.current)return evidenceProjection(original);
  const {digest,...auditBody}=audit||{};
  if(row.schemaVersion!==1||row.institutionId!==original.institutionId||
    row.evidenceDocumentId!==documentIdFor(original)||
    !audit||audit.action!=='approve'||audit.revision!==row.current.revision||
    audit.digest!==row.approvalAuditDigest||audit.digest!==fingerprint(auditBody)||
    audit.approvedDigest!==fingerprint(row.current)||
    audit.institutionId!==row.institutionId||
    audit.evidenceDocumentId!==row.evidenceDocumentId||
    audit.actorUid!==row.current.approvedBy||
    row.current.proposedBy===row.current.approvedBy)
    throw new Error('academic_correction_audit_invalid');
  const checked=verifyEnvelope(row.current.envelope,manifest,now,{fresh:false});
  if(checked.statement.evidenceDocumentId!==row.evidenceDocumentId||
    checked.statement.studentUid!==original.studentUid||
    checked.statement.sourceSystem!==original.sourceSystem||
    checked.statement.sourceRecordId!==original.sourceRecordId||
    checked.statement.kind!==original.kind||
    checked.statement.disciplineId!==original.disciplineId||
    fingerprint(replacement(checked.statement))!==fingerprint(row.current.record))
    throw new Error('academic_correction_audit_invalid');
  return row.current.record;
}
/** Pure analytics projection. Neither an unapproved submission nor a forged
 * client-side value can overwrite immutable imported evidence. Each approved
 * overlay needs its original source signature, approval audit and event key. */
function projectEffectiveImported({original,amendment,latestAudit,approvalAudit,
  eventMarker,manifest,now}){
  if(!amendment)return original;
  const row=amendment;
  if(row.schemaVersion!==1||row.institutionId!==original.institutionId||
    row.evidenceDocumentId!==documentIdFor(original)||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>1000||
    !['submitted','approved','revoked','rejected'].includes(row.status)||
    !latestAudit||latestAudit.institutionId!==row.institutionId||
    latestAudit.evidenceDocumentId!==row.evidenceDocumentId||
    latestAudit.revision!==row.revision||
    latestAudit.stateDigest!==stateDigest(row)||
    latestAudit.digest!==row.auditDigest)
    throw new Error('academic_correction_audit_invalid');
  const {digest,...auditBody}=latestAudit;
  if(digest!==fingerprint(auditBody))
    throw new Error('academic_correction_audit_invalid');
  if(row.status==='submitted'){
    if(!row.pending||latestAudit.action!=='propose')
      throw new Error('academic_correction_audit_invalid');
  }else if(row.pending!==null||
    latestAudit.action!==(row.status==='rejected'?'reject':'approve'))
    throw new Error('academic_correction_audit_invalid');
  if(!row.current){
    if(row.approvalAuditDigest!==null||
      ['approved','revoked'].includes(row.status)||eventMarker)
      throw new Error('academic_correction_audit_invalid');
    return original;
  }
  const result=verifyApproval({original,row,audit:approvalAudit,manifest,now});
  const checked=verifyEnvelope(row.current.envelope,manifest,now,{fresh:false});
  const s=checked.statement;
  if(!eventMarker||eventMarker.institutionId!==original.institutionId||
    eventMarker.evidenceDocumentId!==row.evidenceDocumentId||
    eventMarker.sourceSystem!==s.sourceSystem||eventMarker.keyId!==s.keyId||
    eventMarker.eventId!==s.eventId||
    eventMarker.signatureDigest!==checked.digest||
    eventMarker.approvalRevision!==row.current.revision||
    eventMarker.approvedBy!==row.current.approvedBy)
    throw new Error('academic_correction_event_invalid');
  if(row.status==='approved'&&result===null||
    row.status==='revoked'&&result!==null||
    row.status==='submitted'&&row.pending===null)
    throw new Error('academic_correction_audit_invalid');
  return result===null?null:{...original,...result};
}
function assertAmendmentChain(row,events){
  if(!row||!Number.isSafeInteger(row.revision)||row.revision<1||
    row.revision>150||!Array.isArray(events)||events.length!==row.revision)
    throw new Error('academic_correction_audit_invalid');
  let prior=null;
  for(let i=0;i<events.length;i++){
    const event=events[i];
    if(!event||event.schemaVersion!==1||
      event.institutionId!==row.institutionId||
      event.evidenceDocumentId!==row.evidenceDocumentId||
      event.revision!==i+1||event.previousRevision!==i||
      event.previousDigest!==(prior?.digest||null)||
      !['propose','approve','reject'].includes(event.action))
      throw new Error('academic_correction_audit_invalid');
    const {digest,...body}=event;
    if(digest!==fingerprint(body))
      throw new Error('academic_correction_audit_invalid');
    prior=event;
  }
  if(prior.digest!==row.auditDigest||prior.stateDigest!==stateDigest(row))
    throw new Error('academic_correction_audit_invalid');
  return events;
}
module.exports={readManifest,validatePolicy,selectPolicy,validStatement,verifyEnvelope,
  fingerprint,replacement,validateTarget,auditEvent,verifyApproval,evidenceProjection,
  stateDigest,documentIdFor,projectEffectiveImported,assertAmendmentChain};
