'use strict';
const {txAll}=require('./tx_all.cjs');
/** Atomic append-only signed events + current source binding + uniqueness. */
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const G=require('./academy_external_source_governance_logic.cjs');
const GT=require('./academy_external_source_governance_transaction.cjs');
const I=require('./academy_external_identity_transaction.cjs');
function paths(db,institutionId){
  D.assertInstitution(institutionId);
  const root=db.collection('institutions').doc(institutionId);
  return {events:root.collection('academy_external_events'),
    bindings:root.collection('academy_external_bindings'),
    unique:root.collection('academy_external_unique_records')};
}
function bindingKey(s){return P.keyFor(s.departmentId,s.kind,s.record.recordId,s.sourceId);}
function eventKey(s){return P.keyFor(s.sourceId,s.eventId);}
function uniqueKey(s){return P.keyFor(s.sourceId,s.kind,s.record.sourceRecordId);}
function signedBindingMatches(b,e,manifest,at){
  if(!b||!e)return null;
  try{
    const result=P.verifyEnvelope({statement:e.statement,signature:e.signature},
      manifest,at,{checkFreshness:false});
    const s=result.statement;
    if(e.sha256!==result.sha256||b.sha256!==result.sha256||
      b.sequence!==s.sequence||b.status!==s.record.status||
      b.sourceId!==s.sourceId||b.keyId!==s.keyId||
      b.kind!==s.kind||b.recordId!==s.record.recordId||
      b.subjectUid!==s.record.subjectUid||b.sourceRecordId!==s.record.sourceRecordId||
      b.externalPersonId!==s.record.externalPersonId||
      b.departmentId!==s.departmentId||b.institutionId!==s.institutionId||
      b.authorizationRef!==result.authorizationRef||b.purpose!==result.purpose||
      b.lastEventId!==s.eventId||e.institutionId!==s.institutionId||
      e.departmentId!==s.departmentId||e.eventId!==s.eventId||
      e.sequence!==s.sequence||e.sourceId!==s.sourceId||e.keyId!==s.keyId||
      e.kind!==s.kind||e.authorizationRef!==result.authorizationRef||
      e.purpose!==result.purpose)return null;
    return s;
  }catch(_){return null;}
}
async function commit({db,auth,envelope,manifest,now,serverTimestamp}){
  const verified=P.verifyEnvelope(envelope,manifest,now());
  const s=verified.statement;
  D.assertActor(auth,s.institutionId,'admin');
  const p=T.paths(db,s.institutionId,s.departmentId,s.record.recordId);
  const sources=paths(db,s.institutionId);
  const bound=sources.bindings.doc(bindingKey(s));
  const event=sources.events.doc(eventKey(s));
  const unique=sources.unique.doc(uniqueKey(s));
  const approval=db.collection('institutions').doc(s.institutionId)
    .collection('academy_external_source_approvals')
    .doc(P.sourceApprovalKey(s));
  return db.runTransaction(async tx=>{
    await T.publishedDepartment(tx,p.catalog,s.institutionId,s.departmentId);
    await T.accessFor(tx,p,auth,'approve');
    const trustSnap=await tx.get(approval);
    G.assertApprovedSource(trustSnap.exists?trustSnap.data():null,verified.policy);
    await GT.previousAudit(tx,GT.refs(db,s.institutionId,verified.policy,s.departmentId),
      trustSnap.data());
    await I.assertMapping(tx,db,s,verified.policy);
    const recordSnap=await tx.get(p.record);
    if(!recordSnap.exists)throw new Error('internal_record_not_found');
    const internal=recordSnap.data();
    const match=P.matchInternal(internal,s);
    if(match.status==='identity_mismatch')throw new Error('signed_subject_identity_mismatch');
    const [priorEvent,priorBinding,priorUnique]=await txAll([
      tx.get(event),tx.get(bound),tx.get(unique)]);
    const prior=priorBinding.exists?priorBinding.data():null;
    if(prior){
      const previous=await tx.get(sources.events.doc(P.keyFor(prior.sourceId,prior.lastEventId)));
      if(!previous.exists||!signedBindingMatches(prior,previous.data(),manifest,now()))
        throw new Error('previous_source_integrity_failed');
    }
    // A repeated request succeeds only if the exact committed event is intact.
    if(priorEvent.exists){
      const e=priorEvent.data();
      if(e.sha256!==verified.sha256||e.signature!==envelope.signature||
        e.eventId!==s.eventId||e.sequence!==s.sequence||
        e.institutionId!==s.institutionId||e.departmentId!==s.departmentId||
        e.sourceId!==s.sourceId||e.keyId!==s.keyId||e.kind!==s.kind||
        !e.statement||P.canonicalJson(e.statement)!==P.canonicalJson(s)||
        !prior||!priorUnique.exists||prior.sequence<s.sequence||
        prior.sourceRecordId!==s.record.sourceRecordId||
        prior.externalPersonId!==s.record.externalPersonId||
        prior.subjectUid!==s.record.subjectUid||
        prior.recordId!==s.record.recordId||
        priorUnique.data().bindingId!==bound.id||
        priorUnique.data().subjectUid!==s.record.subjectUid||
        priorUnique.data().recordId!==s.record.recordId||
        (prior.sequence===s.sequence&&
          (prior.lastEventId!==s.eventId||prior.sha256!==verified.sha256)))
        throw new Error('source_event_replay_conflict');
      return {alreadyApplied:true,status:match.status,sequence:s.sequence};
    }
    if(!prior&&s.sequence!==1||prior&&s.sequence!==prior.sequence+1)
      throw new Error('source_sequence_conflict');
    if(!prior&&s.record.status==='revoked')
      throw new Error('source_revocation_without_record');
    if(prior&&(prior.sourceRecordId!==s.record.sourceRecordId||
      prior.externalPersonId!==s.record.externalPersonId||
      prior.subjectUid!==s.record.subjectUid))throw new Error('source_identity_immutable');
    if(priorUnique.exists){
      const u=priorUnique.data();
      if(u.bindingId!==bound.id||u.subjectUid!==s.record.subjectUid||
        u.recordId!==s.record.recordId||u.departmentId!==s.departmentId)
        throw new Error('external_record_mapped_twice');
      if(!prior)throw new Error('source_binding_missing');
    } else if(prior)throw new Error('source_unique_index_missing');
    // Signature, authorization policy and original signed statement are kept
    // together. No client can mutate either Firestore collection.
    tx.create(event,{schemaVersion:1,sourceId:s.sourceId,keyId:s.keyId,
      institutionId:s.institutionId,departmentId:s.departmentId,
      kind:s.kind,eventId:s.eventId,sequence:s.sequence,
      statement:s,signature:envelope.signature,sha256:verified.sha256,
      authorizationRef:verified.authorizationRef,purpose:verified.purpose,
      importedByUid:auth.uid,importedAt:serverTimestamp()});
    tx.set(bound,{schemaVersion:1,institutionId:s.institutionId,
      departmentId:s.departmentId,recordId:s.record.recordId,kind:s.kind,
      subjectUid:s.record.subjectUid,sourceId:s.sourceId,keyId:s.keyId,
      sourceRecordId:s.record.sourceRecordId,externalPersonId:s.record.externalPersonId,
      sequence:s.sequence,lastEventId:s.eventId,sha256:verified.sha256,
      status:s.record.status,authorizationRef:verified.authorizationRef,
      purpose:verified.purpose,updatedAt:serverTimestamp()});
    if(!priorUnique.exists)tx.create(unique,{institutionId:s.institutionId,
      departmentId:s.departmentId,kind:s.kind,sourceId:s.sourceId,
      recordId:s.record.recordId,subjectUid:s.record.subjectUid,bindingId:bound.id});
    return {alreadyApplied:false,status:match.status,sequence:s.sequence};
  });
}
/** Always cross-check pointer against the immutable signed event and the
 * currently provisioned trust policy. Missing/revoked keys fail closed. */
async function collect({db,institutionId,departmentId,manifest,rows,
  now=()=>new Date().toISOString()}){
  const p=paths(db,institutionId);
  const snap=await p.bindings.where('departmentId','==',departmentId).limit(301).get();
  if(snap.size>300)throw new Error('external_binding_limit');
  const byRecord=new Map(rows.map(row=>[row.recordId,[]]));
  const approved=new Map();
  const identities=new Map();
  for(const doc of snap.docs){
    const b=doc.data();
    if(b.institutionId!==institutionId||b.departmentId!==departmentId||
      !byRecord.has(b.recordId))continue;
    const item={sourceId:b.sourceId,integrityValid:false};
    const key=P.sourceApprovalKey(b);
    if(!approved.has(key)){
      const state=await db.collection('institutions').doc(institutionId)
        .collection('academy_external_source_approvals').doc(key).get();
      let effective=false;
      if(state.exists){
        try{
          const policy=P.trustFor(manifest,institutionId,b.sourceId,b.keyId,
            b.kind,departmentId);
          G.assertApprovedSource(state.data(),policy);
          await GT.previousAudit({get:ref=>ref.get()},
            GT.refs(db,institutionId,policy,departmentId),state.data());
          effective=true;
        }catch(_){/* approval or its audit cannot be trusted */}
      }
      approved.set(key,effective);
    }
    const event=await p.events.doc(P.keyFor(b.sourceId,b.lastEventId)).get();
    if(event.exists){
      const e=event.data();
      const verified=signedBindingMatches(b,e,manifest,now());
      if(verified){
        try{
          const policy=P.trustFor(manifest,institutionId,b.sourceId,b.keyId,
            b.kind,departmentId);
          if(!approved.get(key))throw new Error('source_governance_audit_integrity_failed');
          const personKey=I.linkKey(verified);
          if(!identities.has(personKey)){
            let valid=false;
            try{
              await I.assertMapping({get:ref=>ref.get()},db,verified,policy);
              valid=true;
            }catch(_){/* identity mapping or audit no longer effective */}
            identities.set(personKey,valid);
          }
          if(!identities.get(personKey))
            throw new Error('identity_mapping_not_independently_approved');
          item.integrityValid=true;item.statement=verified;
        }catch(_){/* no effective institutional approval: fail closed */}
      }
    }
    byRecord.get(b.recordId).push(item);
  }
  return byRecord;
}
module.exports={paths,bindingKey,eventKey,uniqueKey,signedBindingMatches,commit,collect};
