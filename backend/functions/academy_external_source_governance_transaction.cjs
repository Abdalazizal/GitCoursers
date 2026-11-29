'use strict';
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const G=require('./academy_external_source_governance_logic.cjs');
function refs(db,institutionId,policy,departmentId){
  const root=db.collection('institutions').doc(institutionId);
  const sourceId=P.sourceApprovalKey({institutionId,departmentId,
    kind:policy.kind,sourceId:policy.sourceId,keyId:policy.keyId});
  return {sourceId,doc:root.collection('academy_external_source_approvals').doc(sourceId),
    audit:root.collection('academy_external_source_audit')};
}
function stateDigest(doc){
  const {updatedAt,...persistent}=doc;
  return P.hash(P.canonicalJson(persistent));
}
function auditEvent(action,auth,before,after,policy,at,previousDigest=null){
  const event={schemaVersion:1,institutionId:after.institutionId,
    departmentId:after.departmentId,sourceId:after.sourceId,keyId:after.keyId,
    kind:after.kind,revision:after.revision,previousRevision:before?.revision||0,
    action,actorUid:auth.uid,previousStatus:before?.workflowStatus||null,
    newStatus:after.workflowStatus,active:after.active,
    policyDigest:P.policyDigest(policy),stateDigest:stateDigest(after),
    previousDigest,reason:after.pending?.reason||before?.pending?.reason||null,at};
  return {...event,digest:P.hash(P.canonicalJson(event))};
}
function verifyAudit(event){
  if(!event||typeof event!=='object'||typeof event.digest!=='string')
    throw new Error('source_governance_audit_integrity_failed');
  const {digest,...payload}=event;
  if(digest!==P.hash(P.canonicalJson(payload)))
    throw new Error('source_governance_audit_integrity_failed');
  return event;
}
async function previousAudit(tx,src,before){
  if(!before)return null;
  if(!Number.isSafeInteger(before.revision)||before.revision<1)
    throw new Error('source_governance_audit_integrity_failed');
  const snap=await tx.get(src.audit.doc(`${src.sourceId}_r${before.revision}`));
  if(!snap.exists)throw new Error('source_governance_audit_integrity_failed');
  const latest=verifyAudit(snap.data());
  if(latest.revision!==before.revision||latest.stateDigest!==stateDigest(before)||
    latest.institutionId!==before.institutionId||
    latest.departmentId!==before.departmentId||latest.sourceId!==before.sourceId||
    latest.keyId!==before.keyId||latest.kind!==before.kind)
    throw new Error('source_governance_audit_integrity_failed');
  return latest;
}
async function propose({db,auth,input,manifest,now,serverTimestamp}){
  G.validateInput(input,auth);
  const policy=P.trustFor(manifest,input.institutionId,input.sourceId,input.keyId,
    input.kind,input.departmentId);
  const p=T.paths(db,input.institutionId,input.departmentId);
  const src=refs(db,input.institutionId,policy,input.departmentId);
  return db.runTransaction(async tx=>{
    await T.publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    await T.accessFor(tx,p,auth,'approve');
    const snapshot=await tx.get(src.doc);
    const before=snapshot.exists?snapshot.data():null;
    if(before&&(before.institutionId!==input.institutionId||
      before.departmentId!==input.departmentId||before.sourceId!==input.sourceId||
      before.keyId!==input.keyId||before.kind!==input.kind))
      throw new Error('source_immutable_identity');
    const previous=await previousAudit(tx,src,before);
    const next=G.planProposal({input,auth,policy,previous:before});
    tx.set(src.doc,{...next,updatedAt:serverTimestamp()});
    tx.create(src.audit.doc(`${src.sourceId}_r${next.revision}`),
      auditEvent('propose',auth,before,next,policy,now(),previous?.digest||null));
    return {revision:next.revision,status:next.workflowStatus,active:next.active};
  });
}
async function decide({db,auth,input,manifest,now,serverTimestamp}){
  D.assertActor(auth,input?.institutionId,'admin');
  D.assertId(input.departmentId);
  const policy=P.trustFor(manifest,input.institutionId,input.sourceId,input.keyId,
    input.kind,input.departmentId);
  const p=T.paths(db,input.institutionId,input.departmentId);
  const src=refs(db,input.institutionId,policy,input.departmentId);
  return db.runTransaction(async tx=>{
    await T.publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    await T.accessFor(tx,p,auth,'approve');
    const snapshot=await tx.get(src.doc);
    if(!snapshot.exists)throw new Error('source_approval_not_found');
    const before=snapshot.data();
    if(before.institutionId!==input.institutionId||before.departmentId!==input.departmentId||
      before.sourceId!==input.sourceId||before.keyId!==input.keyId||before.kind!==input.kind)
      throw new Error('source_immutable_identity');
    const previous=await previousAudit(tx,src,before);
    const next=G.planDecision({input,auth,policy,previous:before});
    tx.set(src.doc,{...next,updatedAt:serverTimestamp()});
    tx.create(src.audit.doc(`${src.sourceId}_r${next.revision}`),
      auditEvent(input.action,auth,before,next,policy,now(),previous?.digest||null));
    return {revision:next.revision,status:next.workflowStatus,active:next.active};
  });
}
async function history({db,institutionId,departmentId,policy,afterRevision=0}){
  if(!Number.isSafeInteger(afterRevision)||afterRevision<0||afterRevision>1000000)
    throw new Error('invalid_source_audit_cursor');
  const src=refs(db,institutionId,policy,departmentId);
  const snapshot=await src.doc.get();
  if(!snapshot.exists)return {history:[],nextRevision:null,totalRevisions:0,
    integrity:'unconfigured'};
  const current=snapshot.data(),end=Math.min(current.revision,afterRevision+25);
  if(afterRevision>current.revision)throw new Error('invalid_source_audit_cursor');
  let prior=null;
  if(afterRevision>0){
    const snap=await src.audit.doc(`${src.sourceId}_r${afterRevision}`).get();
    if(!snap.exists)throw new Error('source_governance_audit_integrity_failed');
    prior=verifyAudit(snap.data());
    if(prior.revision!==afterRevision)throw new Error('source_governance_audit_integrity_failed');
  }
  const events=[];
  for(let revision=afterRevision+1;revision<=end;revision++){
    const snap=await src.audit.doc(`${src.sourceId}_r${revision}`).get();
    if(!snap.exists)throw new Error('source_governance_audit_integrity_failed');
    const event=verifyAudit(snap.data());
    if(event.revision!==revision||event.previousRevision!==revision-1||
      event.previousDigest!==(prior?.digest||null)||
      event.institutionId!==institutionId||event.departmentId!==departmentId||
      event.sourceId!==policy.sourceId||event.keyId!==policy.keyId||
      event.kind!==policy.kind)
      throw new Error('source_governance_audit_integrity_failed');
    events.push(event);prior=event;
  }
  if(end===current.revision&&(!prior||prior.stateDigest!==stateDigest(current)))
    throw new Error('source_governance_audit_integrity_failed');
  return {history:events,nextRevision:end<current.revision?end:null,
    totalRevisions:current.revision,integrity:'verified_page'};
}
module.exports={refs,stateDigest,auditEvent,verifyAudit,previousAudit,propose,decide,history};
