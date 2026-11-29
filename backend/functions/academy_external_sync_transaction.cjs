'use strict';
/** One-page-at-a-time, crash-replayable server pull. The checkpoint advances
 * only after every signed event has passed the existing approval pipeline. */
const {randomUUID}=require('node:crypto');
const T=require('./academy_department_enterprise_transaction.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const E=require('./academy_external_provenance_transaction.cjs');
const IT=require('./academy_external_identity_transaction.cjs');
const L=require('./academy_external_sync_logic.cjs');
const LEASE_MS=14*60*1000;
const EXPECTED_ERRORS=new Set(['invalid_sync_endpoint','sync_credentials_missing',
  'sync_transport_failed','sync_remote_status','sync_response_type_invalid',
  'sync_response_empty','sync_response_too_large','sync_response_invalid',
  'invalid_sync_page','invalid_sync_cursor','sync_feed_scope_mismatch',
  'duplicate_sync_event','invalid_external_signature','invalid_external_attestation',
  'invalid_signed_statement','invalid_signed_record',
  'source_attestation_expired_or_out_of_scope','source_event_replay_conflict',
  'source_sequence_conflict','source_revocation_without_record',
  'source_binding_missing','source_unique_index_missing',
  'identity_mapping_not_independently_approved',
  'identity_mapping_index_missing','identity_mapping_audit_integrity_failed',
  'source_governance_audit_integrity_failed','external_source_not_independently_approved',
  'source_identity_immutable','source_trust_not_provisioned',
  'source_department_not_authorized','internal_record_not_found',
  'signed_subject_identity_mismatch','department_permission_denied']);
function safeError(error){return EXPECTED_ERRORS.has(error?.message)?error.message:'sync_failed';}
function refs(db,cfg){
  const id=P.keyFor(cfg.institutionId,cfg.departmentId,cfg.kind,
    cfg.sourceId,cfg.keyId,cfg.integrationId);
  const root=db.collection('institutions').doc(cfg.institutionId);
  return {id,state:root.collection('academy_external_sync_state').doc(id),
    audit:root.collection('academy_external_sync_audit')};
}
function receiptRef(r,revision){return r.audit.doc(`${r.id}_r${revision}`);}
function auditReceipt(r,cfg,old,cursor,applied,replayed,errorCode,now,attemptId){
  const payload={schemaVersion:1,institutionId:cfg.institutionId,
    departmentId:cfg.departmentId,kind:cfg.kind,sourceId:cfg.sourceId,
    keyId:cfg.keyId,integrationId:cfg.integrationId,
    revision:(old?.receiptRevision||0)+1,previousDigest:old?.receiptDigest||null,
    attemptId,status:errorCode?'error':'success',
    cursorBeforeDigest:P.hash(old?.cursor||''),cursorAfterDigest:P.hash(cursor||''),
    applied,replayed,errorCode,at:now};
  return {...payload,digest:P.hash(P.canonicalJson(payload))};
}
function verifyReceipt(old,event,cfg){
  if(!old){return true;}
  if((old.receiptRevision||0)===0){
    if(old.receiptDigest)throw new Error('sync_receipt_integrity_failed');
    return true;
  }
  if(!event||!event.digest||event.digest!==old.receiptDigest)
    throw new Error('sync_receipt_integrity_failed');
  const {digest,...payload}=event;
  if(digest!==P.hash(P.canonicalJson(payload))||
    event.revision!==old.receiptRevision||
    event.cursorAfterDigest!==P.hash(old.cursor||'')||
    event.institutionId!==cfg.institutionId||
    event.departmentId!==cfg.departmentId||
    event.sourceId!==cfg.sourceId||event.keyId!==cfg.keyId||
    event.kind!==cfg.kind||event.integrationId!==cfg.integrationId)
    throw new Error('sync_receipt_integrity_failed');
  return true;
}
function assertCheckpointIdentity(row,cfg){
  if(row&&(row.institutionId!==cfg.institutionId||
    row.departmentId!==cfg.departmentId||row.sourceId!==cfg.sourceId||
    row.keyId!==cfg.keyId||row.kind!==cfg.kind||
    row.integrationId!==cfg.integrationId))throw new Error('sync_checkpoint_identity_mismatch');
}
async function assertPriorReceipt(tx,r,before,cfg){
  if(!before)return;
  if(!Number.isSafeInteger(before.receiptRevision)||before.receiptRevision<0||
    before.receiptRevision>1000000)throw new Error('sync_receipt_integrity_failed');
  let event=null;
  if(before.receiptRevision>0){
    const doc=await tx.get(receiptRef(r,before.receiptRevision));
    if(doc.exists)event=doc.data();
  }
  verifyReceipt(before,event,cfg);
}
async function acquire({db,config,policy,auth,now,serverTimestamp,attemptId}){
  const r=refs(db,config),p=T.paths(db,config.institutionId,config.departmentId);
  return db.runTransaction(async tx=>{
    await T.publishedDepartment(tx,p.catalog,config.institutionId,config.departmentId);
    await T.accessFor(tx,p,auth,'approve');
    await IT.requireSource(tx,db,config,policy);
    const snapshot=await tx.get(r.state),before=snapshot.exists?snapshot.data():null;
    assertCheckpointIdentity(before,config);
    await assertPriorReceipt(tx,r,before,config);
    const timestamp=Date.parse(now());
    if(!Number.isFinite(timestamp))throw new Error('invalid_sync_clock');
    if(before?.leaseOwner&&before.leaseUntilMs>timestamp)
      return {busy:true};
    tx.set(r.state,{...before,schemaVersion:1,
      institutionId:config.institutionId,departmentId:config.departmentId,
      kind:config.kind,sourceId:config.sourceId,keyId:config.keyId,
      integrationId:config.integrationId,cursor:before?.cursor||null,
      receiptRevision:before?.receiptRevision||0,
      receiptDigest:before?.receiptDigest||null,
      status:before?.status||'never_run',leaseOwner:attemptId,
      leaseUntilMs:timestamp+LEASE_MS,updatedAt:serverTimestamp()});
    return {busy:false,cursor:before?.cursor||null};
  });
}
async function finish({db,config,attemptId,expectedCursor,newCursor,
  applied,replayed,errorCode,now,serverTimestamp}){
  const r=refs(db,config);
  return db.runTransaction(async tx=>{
    const snap=await tx.get(r.state);
    if(!snap.exists||snap.data().leaseOwner!==attemptId||
      snap.data().cursor!==expectedCursor)throw new Error('sync_lease_lost');
    const old=snap.data();
    await assertPriorReceipt(tx,r,old,config);
    const cursor=errorCode?expectedCursor:newCursor;
    const receipt=auditReceipt(r,config,old,cursor,applied,replayed,
      errorCode,now(),attemptId);
    tx.create(receiptRef(r,receipt.revision),receipt);
    tx.set(r.state,{...old,cursor,
      receiptRevision:receipt.revision,receiptDigest:receipt.digest,
      status:receipt.status,lastRunAt:receipt.at,
      lastApplied:applied,lastReplayed:replayed,lastErrorCode:errorCode,
      leaseOwner:null,leaseUntilMs:0,updatedAt:serverTimestamp()});
    return {status:receipt.status,receiptRevision:receipt.revision,
      applied,replayed};
  });
}
async function syncOnce({db,config,manifest,credentials,userLookup,
  now=()=>new Date().toISOString(),fetchImpl=globalThis.fetch,
  serverTimestamp=()=>new Date().toISOString(),attemptId=randomUUID()}){
  L.validateConfig(config);
  if(!config.enabled)return {status:'disabled',applied:0,replayed:0};
  const policy=L.assertTrust(config,manifest);
  const token=L.readCredentials(credentials,config);
  const auth=L.assertServiceUser(await userLookup(config.serviceUid),config);
  const lease=await acquire({db,config,policy,auth,now,serverTimestamp,attemptId});
  if(lease.busy)return {status:'busy',applied:0,replayed:0};
  let applied=0,replayed=0;
  try{
    const page=await L.fetchPage({config,cursor:lease.cursor,token,fetchImpl});
    L.validatePage(page,config,lease.cursor,manifest,now());
    for(const envelope of page.events){
      const result=await E.commit({db,auth,envelope,manifest,now,serverTimestamp});
      if(result.alreadyApplied)replayed++;else applied++;
    }
    return await finish({db,config,attemptId,expectedCursor:lease.cursor,
      newCursor:page.nextCursor,applied,replayed,errorCode:null,now,serverTimestamp});
  }catch(error){
    await finish({db,config,attemptId,expectedCursor:lease.cursor,
      newCursor:lease.cursor,applied,replayed,errorCode:safeError(error),
      now,serverTimestamp});
    throw error;
  }
}
async function syncAll({db,configs,manifest,credentials,userLookup,now,fetchImpl,
  serverTimestamp}){
  const results=[];
  for(const config of configs){
    if(!config.enabled)continue;
    try{
      const result=await syncOnce({db,config,manifest,credentials,userLookup,
        now,fetchImpl,serverTimestamp});
      results.push({integrationId:config.integrationId,...result});
    }catch(error){results.push({integrationId:config.integrationId,
      status:'error',errorCode:safeError(error)});}
  }
  return results;
}
module.exports={LEASE_MS,refs,receiptRef,auditReceipt,verifyReceipt,
  assertCheckpointIdentity,assertPriorReceipt,safeError,acquire,finish,syncOnce,syncAll};
