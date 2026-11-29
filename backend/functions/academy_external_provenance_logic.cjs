'use strict';
/** A signed SIS/HR attestation corroborates an *independently approved* internal
 * record; it never creates enrollment, staff or academic achievement itself. */
const {createHash,createPublicKey,verify}=require('node:crypto');
const D=require('./academy_department_enterprise_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const SOURCE=/^[A-Za-z0-9_.-]{3,80}$/;
const EXTERNAL=/^[A-Za-z0-9_.:-]{1,160}$/;
const SHA=/^[a-f0-9]{64}$/;
const B64=/^[A-Za-z0-9_-]{86}$/;
const PURPOSE={enrollment:'student_enrollment',staff:'staff_employment'};
function ownKeys(obj,keys){
  return !!obj&&typeof obj==='object'&&!Array.isArray(obj)&&
    Object.keys(obj).every(k=>keys.includes(k))&&keys.every(k=>Object.hasOwn(obj,k));
}
function canonical(value){
  if(Array.isArray(value))return value.map(canonical);
  if(value&&typeof value==='object')return Object.fromEntries(
    Object.keys(value).sort().map(k=>[k,canonical(value[k])]));
  return value;
}
function canonicalJson(value){return JSON.stringify(canonical(value));}
function hash(value){return createHash('sha256').update(value).digest('hex');}
function keyFor(...parts){return hash(JSON.stringify(parts));}
function policyDigest(policy){
  const {key, ...publicPolicy}=policy;
  return hash(canonicalJson(publicPolicy));
}
function sourceApprovalKey({institutionId,departmentId,kind,sourceId,keyId}){
  return keyFor(institutionId,departmentId,kind,sourceId,keyId);
}
function iso(value){return typeof value==='string'&&
  /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,3})?Z$/.test(value)&&
  Number.isFinite(Date.parse(value))&&
  new Date(value).toISOString().slice(0,19)===value.slice(0,19);}
function validPolicy(p){
  if(!ownKeys(p,['institutionId','sourceId','keyId','kind','purpose','authorizationRef',
    'validFrom','validUntil','departments','publicKeyPem','active'])||
    typeof p.active!=='boolean'||!ID.test(p.institutionId||'')||!SOURCE.test(p.sourceId||'')||
    !SOURCE.test(p.keyId||'')||!Object.hasOwn(PURPOSE,p.kind)||
    p.purpose!==PURPOSE[p.kind]||
    !/^SHCA-AUTH-[A-Za-z0-9-]{8,80}$/.test(p.authorizationRef||'')||
    !iso(p.validFrom)||!iso(p.validUntil)||p.validFrom>=p.validUntil||
    !Array.isArray(p.departments)||p.departments.length<1||p.departments.length>100||
    new Set(p.departments).size!==p.departments.length||
    p.departments.some(d=>!ID.test(d))||
    typeof p.publicKeyPem!=='string'||p.publicKeyPem.length>1500)throw new Error('untrusted_source_configuration');
  let key;
  try{key=createPublicKey(p.publicKeyPem);}catch(_){throw new Error('untrusted_source_configuration');}
  if(key.asymmetricKeyType!=='ed25519')throw new Error('untrusted_source_configuration');
  return {...p,key};
}
function trustFor(manifest,institutionId,sourceId,keyId,kind,departmentId){
  if(!Array.isArray(manifest)||manifest.length>100)throw new Error('source_trust_not_provisioned');
  const matches=manifest.filter(p=>p.institutionId===institutionId&&p.sourceId===sourceId&&
    p.keyId===keyId&&p.kind===kind);
  if(matches.length!==1)throw new Error('source_trust_not_provisioned');
  const p=validPolicy(matches[0]);
  if(!p.active)throw new Error('source_trust_disabled');
  if(!p.departments.includes(departmentId))throw new Error('source_department_not_authorized');
  return p;
}
function readManifest(raw){
  if(typeof raw!=='string'||raw.length>250000)throw new Error('source_trust_not_provisioned');
  let manifest;
  try{manifest=JSON.parse(raw);}catch(_){throw new Error('source_trust_not_provisioned');}
  if(!Array.isArray(manifest)||manifest.length>100)throw new Error('source_trust_not_provisioned');
  const seen=new Set();
  for(const entry of manifest){
    const policy=validPolicy(entry);
    const id=keyFor(policy.institutionId,policy.sourceId,policy.keyId,policy.kind);
    if(seen.has(id))throw new Error('duplicate_source_policy');
    seen.add(id);
  }
  return manifest;
}
function validateStatement(s){
  if(!ownKeys(s,['schemaVersion','institutionId','departmentId','sourceId','keyId',
    'kind','eventId','sequence','issuedAt','expiresAt','record'])||s.schemaVersion!==1||
    !ID.test(s.institutionId||'')||!ID.test(s.departmentId||'')||
    !SOURCE.test(s.sourceId||'')||!SOURCE.test(s.keyId||'')||
    !SOURCE.test(s.eventId||'')||!Object.hasOwn(PURPOSE,s.kind)||
    !Number.isSafeInteger(s.sequence)||s.sequence<1||s.sequence>1000000||
    !iso(s.issuedAt)||!iso(s.expiresAt)||s.expiresAt<=s.issuedAt)
    throw new Error('invalid_signed_statement');
  const r=s.record;
  const required=['recordId','subjectUid','sourceRecordId','externalPersonId','status'];
  const details=s.kind==='enrollment'?
    ['cohortId','enrolledOn','sourceReference']:['role'];
  if(!ownKeys(r,[...required,...details])||
    !ID.test(r.recordId||'')||!ID.test(r.subjectUid||'')||
    !EXTERNAL.test(r.sourceRecordId||'')||!EXTERNAL.test(r.externalPersonId||'')||
    !['active','revoked'].includes(r.status)||
    (s.kind==='enrollment'&&(!ID.test(r.cohortId||'')||
      !D.validDate(r.enrolledOn)||typeof r.sourceReference!=='string'||
      r.sourceReference.length<8||r.sourceReference.length>160))||
    (s.kind==='staff'&&!['head','teacher','coordinator','advisor'].includes(r.role)))
    throw new Error('invalid_signed_record');
  return s;
}
function verifyEnvelope(envelope,manifest,now,{checkFreshness=true}={}){
  if(!ownKeys(envelope,['statement','signature'])||
    typeof envelope.signature!=='string'||!B64.test(envelope.signature)||
    canonicalJson(envelope).length>16000)throw new Error('invalid_external_attestation');
  const statement=validateStatement(envelope.statement);
  const policy=trustFor(manifest,statement.institutionId,statement.sourceId,
    statement.keyId,statement.kind,statement.departmentId);
  const time=Date.parse(now),issued=Date.parse(statement.issuedAt),expires=Date.parse(statement.expiresAt);
  if(!Number.isFinite(time)||issued<Date.parse(policy.validFrom)||
    issued>Date.parse(policy.validUntil)||time>Date.parse(policy.validUntil)||
    expires-issued>7*86400000||
    (checkFreshness&&(issued-time>5*60000||time>expires)))
    throw new Error('source_attestation_expired_or_out_of_scope');
  const bytes=Buffer.from(envelope.signature,'base64url');
  if(bytes.length!==64||bytes.toString('base64url')!==envelope.signature||
    !verify(null,Buffer.from(canonicalJson(statement)),policy.key,bytes))
    throw new Error('invalid_external_signature');
  return {statement,policy,sha256:hash(canonicalJson(envelope)),purpose:policy.purpose,
    authorizationRef:policy.authorizationRef};
}
function matchInternal(row,statement){
  if(!row||row.institutionId!==statement.institutionId||
    row.departmentId!==statement.departmentId||row.recordId!==statement.record.recordId||
    row.type!==statement.kind)return {status:'identity_mismatch',differences:['record']};
  const c=row.current,r=statement.record;
  const expected=statement.kind==='enrollment'?'studentUid':'userUid';
  if(c?.[expected]!==r.subjectUid)return {status:'identity_mismatch',differences:['subjectUid']};
  if(c?.active!==true)return {status:'internal_inactive',differences:['active']};
  if(r.status==='revoked')return {status:'external_revoked',differences:[]};
  const names=statement.kind==='enrollment'?['cohortId','enrolledOn','sourceReference']:['role'];
  const differences=names.filter(name=>c[name]!==r[name]);
  return {status:differences.length?'conflict':'corroborated',differences};
}
function reconcile(row,attestations){
  if(!row?.current?.active)return {status:'internal_inactive',sources:[]};
  if(!['staff','enrollment'].includes(row.type))return {status:'not_applicable',sources:[]};
  if(!attestations.length)return {status:'internal_only',sources:[]};
  const sources=attestations.map(item=>{
    if(!item?.integrityValid)return {sourceId:item?.sourceId||null,status:'integrity_failed',differences:[]};
    const match=matchInternal(row,item.statement);
    return {sourceId:item.sourceId,status:match.status,differences:match.differences,
      sourceRecordId:item.statement.record.sourceRecordId,sequence:item.statement.sequence,
      issuedAt:item.statement.issuedAt};
  });
  const statuses=sources.map(x=>x.status);
  const status=statuses.includes('integrity_failed')?'integrity_failed':
    statuses.includes('conflict')||statuses.includes('identity_mismatch')?'conflict':
    statuses.includes('external_revoked')?'external_revoked':
    statuses.every(x=>x==='corroborated')?'corroborated':'internal_only';
  return {status,sources};
}
module.exports={canonicalJson,hash,keyFor,policyDigest,sourceApprovalKey,
  readManifest,trustFor,verifyEnvelope,
  validateStatement,matchInternal,reconcile,PURPOSE};
