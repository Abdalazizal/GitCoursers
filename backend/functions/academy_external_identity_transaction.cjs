'use strict';
const {txAll}=require('./tx_all.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const G=require('./academy_external_source_governance_logic.cjs');
const GT=require('./academy_external_source_governance_transaction.cjs');
const I=require('./academy_external_identity_logic.cjs');
function linkKey(s){return P.keyFor(s.institutionId,s.departmentId,s.kind,
  s.sourceId,s.keyId,s.subjectUid||s.record?.subjectUid);}
function personKey(s){return P.keyFor(s.institutionId,s.departmentId,s.kind,
  s.sourceId,s.keyId,s.externalPersonId||s.record?.externalPersonId);}
function refs(db,s){
  D.assertInstitution(s.institutionId);D.assertId(s.departmentId);
  const root=db.collection('institutions').doc(s.institutionId);
  const links=root.collection('academy_external_identity_links');
  return {key:linkKey(s),link:links.doc(linkKey(s)),
    person:root.collection('academy_external_identity_unique').doc(personKey(s)),
    audit:root.collection('academy_external_identity_audit')};
}
function eventRef(r,revision){return r.audit.doc(`${r.key}_r${revision}`);}
function auditEvent(action,auth,before,after,policy,at,previousDigest=null){
  const data={schemaVersion:1,institutionId:after.institutionId,
    departmentId:after.departmentId,sourceId:after.sourceId,keyId:after.keyId,
    kind:after.kind,subjectUid:after.subjectUid,externalPersonId:after.externalPersonId,
    revision:after.revision,previousRevision:before?.revision||0,
    action,actorUid:auth.uid,previousStatus:before?.workflowStatus||null,
    newStatus:after.workflowStatus,active:after.active,
    reason:after.pending?.reason||before?.pending?.reason||null,
    evidenceReference:after.pending?.evidenceReference||before?.pending?.evidenceReference||
      after.evidenceReference||null,
    policyDigest:P.policyDigest(policy),stateDigest:GT.stateDigest(after),
    previousDigest,at};
  return {...data,digest:P.hash(P.canonicalJson(data))};
}
async function previousAudit(reader,r,before){
  if(!before)return null;
  if(!Number.isSafeInteger(before.revision)||before.revision<1)
    throw new Error('identity_mapping_audit_integrity_failed');
  const snap=await reader.get(eventRef(r,before.revision));
  if(!snap.exists)throw new Error('identity_mapping_audit_integrity_failed');
  let event;
  try{event=GT.verifyAudit(snap.data());}catch(_){
    throw new Error('identity_mapping_audit_integrity_failed');
  }
  if(event.revision!==before.revision||event.stateDigest!==GT.stateDigest(before)||
    event.institutionId!==before.institutionId||
    event.departmentId!==before.departmentId||event.sourceId!==before.sourceId||
    event.keyId!==before.keyId||event.kind!==before.kind||
    event.subjectUid!==before.subjectUid||
    event.externalPersonId!==before.externalPersonId)
    throw new Error('identity_mapping_audit_integrity_failed');
  return event;
}
function matchingIndex(index,r,s){
  if(!index||index.mappingKey!==r.key||
    index.subjectUid!==s.subjectUid||
    index.externalPersonId!==s.externalPersonId||
    index.departmentId!==s.departmentId||index.institutionId!==s.institutionId||
    index.kind!==s.kind||index.sourceId!==s.sourceId||index.keyId!==s.keyId)
    throw new Error('identity_mapping_person_collision');
}
function indexData(s,r,status){
  return {schemaVersion:1,institutionId:s.institutionId,
    departmentId:s.departmentId,kind:s.kind,sourceId:s.sourceId,
    keyId:s.keyId,subjectUid:s.subjectUid,
    externalPersonId:s.externalPersonId,mappingKey:r.key,status};
}
async function requireSource(tx,db,input,policy){
  const source=GT.refs(db,input.institutionId,policy,input.departmentId);
  const snap=await tx.get(source.doc);
  G.assertApprovedSource(snap.exists?snap.data():null,policy);
  await GT.previousAudit(tx,source,snap.data());
}
async function propose({db,auth,input,manifest,now,serverTimestamp}){
  I.validateProposal(input,auth);
  const policy=P.trustFor(manifest,input.institutionId,input.sourceId,input.keyId,
    input.kind,input.departmentId);
  const r=refs(db,input),p=T.paths(db,input.institutionId,input.departmentId);
  return db.runTransaction(async tx=>{
    await T.publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    await T.accessFor(tx,p,auth,'approve');
    await requireSource(tx,db,input,policy);
    const [snapshot,person]=await txAll([tx.get(r.link),tx.get(r.person)]);
    const before=snapshot.exists?snapshot.data():null;
    const audit=await previousAudit(tx,r,before);
    const next=I.planProposal({input,auth,policy,previous:before});
    if(person.exists)matchingIndex(person.data(),r,input);
    if(input.action==='unlink'&&!person.exists)
      throw new Error('identity_mapping_index_missing');
    if(input.action==='link'&&!person.exists)
      tx.create(r.person,indexData(input,r,'reserved'));
    tx.set(r.link,{...next,updatedAt:serverTimestamp()});
    tx.create(eventRef(r,next.revision),auditEvent('propose',auth,before,next,
      policy,now(),audit?.digest||null));
    return {revision:next.revision,status:next.workflowStatus,active:next.active};
  });
}
async function decide({db,auth,input,manifest,now,serverTimestamp}){
  I.validateDecision(input,auth);
  const policy=P.trustFor(manifest,input.institutionId,input.sourceId,input.keyId,
    input.kind,input.departmentId);
  const r=refs(db,input),p=T.paths(db,input.institutionId,input.departmentId);
  return db.runTransaction(async tx=>{
    await T.publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    await T.accessFor(tx,p,auth,'approve');
    await requireSource(tx,db,input,policy);
    const [snapshot,person]=await txAll([tx.get(r.link),tx.get(r.person)]);
    if(!snapshot.exists)throw new Error('identity_mapping_not_found');
    const before=snapshot.data();
    const audit=await previousAudit(tx,r,before);
    const next=I.planDecision({input,auth,policy,previous:before});
    if(!person.exists)throw new Error('identity_mapping_index_missing');
    matchingIndex(person.data(),r,input);
    tx.set(r.link,{...next,updatedAt:serverTimestamp()});
    if(input.action==='approve'){
      if(next.active)tx.set(r.person,indexData(input,r,'active'));
      else tx.delete(r.person);
    }else if(!before.active)tx.delete(r.person);
    tx.create(eventRef(r,next.revision),auditEvent(input.action,auth,before,next,
      policy,now(),audit?.digest||null));
    return {revision:next.revision,status:next.workflowStatus,active:next.active};
  });
}
/** Evaluate identity, its one-to-one index, and latest audited approval. */
async function assertMapping(reader,db,statement,policy){
  const r=refs(db,statement);
  const [snap,person]=await txAll([reader.get(r.link),reader.get(r.person)]);
  I.assertEffective(snap.exists?snap.data():null,statement,policy);
  if(!person.exists||person.data().status!=='active')
    throw new Error('identity_mapping_index_missing');
  matchingIndex(person.data(),r,{...statement,subjectUid:statement.record.subjectUid,
    externalPersonId:statement.record.externalPersonId});
  await previousAudit(reader,r,snap.data());
  return true;
}
async function history({db,statement,policy,afterRevision=0}){
  if(!Number.isSafeInteger(afterRevision)||afterRevision<0||afterRevision>1000000)
    throw new Error('invalid_identity_audit_cursor');
  const r=refs(db,statement),snap=await r.link.get();
  if(!snap.exists)return {history:[],nextRevision:null,totalRevisions:0,
    integrity:'unconfigured'};
  const current=snap.data();
  I.immutable(current,{...statement,subjectUid:statement.subjectUid,
    externalPersonId:statement.externalPersonId});
  if(afterRevision>current.revision)throw new Error('invalid_identity_audit_cursor');
  const end=Math.min(current.revision,afterRevision+25);
  let prior=null;
  if(afterRevision>0){
    const old=await eventRef(r,afterRevision).get();
    if(!old.exists)throw new Error('identity_mapping_audit_integrity_failed');
    try{prior=GT.verifyAudit(old.data());}catch(_){
      throw new Error('identity_mapping_audit_integrity_failed');
    }
  }
  const history=[];
  for(let revision=afterRevision+1;revision<=end;revision++){
    const event=await eventRef(r,revision).get();
    if(!event.exists)throw new Error('identity_mapping_audit_integrity_failed');
    let value;
    try{value=GT.verifyAudit(event.data());}catch(_){
      throw new Error('identity_mapping_audit_integrity_failed');
    }
    if(value.revision!==revision||value.previousRevision!==revision-1||
      value.previousDigest!==(prior?.digest||null)||
      value.institutionId!==statement.institutionId||
      value.departmentId!==statement.departmentId||
      value.sourceId!==statement.sourceId||value.keyId!==statement.keyId||
      value.kind!==statement.kind||value.subjectUid!==statement.subjectUid||
      value.externalPersonId!==statement.externalPersonId)
      throw new Error('identity_mapping_audit_integrity_failed');
    history.push(value);prior=value;
  }
  if(end===current.revision&&(!prior||prior.stateDigest!==GT.stateDigest(current)))
    throw new Error('identity_mapping_audit_integrity_failed');
  return {history,nextRevision:end<current.revision?end:null,
    totalRevisions:current.revision,integrity:'verified_page'};
}
module.exports={refs,linkKey,personKey,eventRef,auditEvent,previousAudit,
  matchingIndex,indexData,requireSource,propose,decide,assertMapping,history};
