'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const P=require('./academy_foundation_policy.cjs');
const G=require('./academy_foundation_governance_policy.cjs');
const L=require('./academy_foundation_backup_logic.cjs');
async function readSettingsTx(tx,db){
 const raw={};
 for(const key of L.ALLOWED){const snap=await tx.get(db.collection('foundation_settings').doc(key));if(snap.exists)raw[key]=snap.data().value;}
 return L.normalizeSettings(raw);
}
async function createSettingsBackup({db,auth,timestamp,includePolicy=false,includeGovernance=false}){
 if(includeGovernance&&!includePolicy)throw Error('invalid_backup_settings');
 const actor=assertRoot(auth),ref=db.collection('foundation_settings_backups').doc(),audit=db.collection('foundation_audit').doc();
 return db.runTransaction(async tx=>{
  const settings=await readSettingsTx(tx,db),policy=includePolicy?P.fromSnapshot(await tx.get(P.ref(db))):undefined;
  const governance=includeGovernance?G.fromSnapshot(await tx.get(G.ref(db))):undefined;
  const sha256=L.snapshotHash(settings,policy,governance);
  tx.create(ref,{schemaVersion:includeGovernance?3:includePolicy?2:1,settings,...(includePolicy?{policy}:{}),...(includeGovernance?{governance}:{}),sha256,createdBy:actor,createdAt:timestamp(),status:'available'});
  tx.create(audit,{actor,action:'settings_backup_created',target:ref.id,createdAt:timestamp()});
  return {snapshotId:ref.id,sha256,settingsCount:Object.keys(settings).length,...(includePolicy?{includesPolicy:true}:{}),...(includeGovernance?{includesGovernance:true}:{})};
 });
}
async function commitSettingsRestore({db,auth,input,operation,timestamp,now=Date.now,lookupOwner}){
 const actor=assertRoot(auth),plan=L.validateRestore(input,auth);
 const ref=db.collection('foundation_settings_backups').doc(plan.snapshotId),audit=db.collection('foundation_audit').doc();
 return db.runTransaction(async tx=>{
  const snap=await tx.get(ref),journal=await tx.get(operation);
  if(!journal.exists||journal.data().status!=='pending'||journal.data().actorUid!==actor||journal.data().snapshotId!==plan.snapshotId||journal.data().kind!=='settings_restore')throw Error('invalid_restore_operation');
  if(!snap.exists||snap.data().status!=='available')throw Error('invalid_snapshot_id');
  const {settings,policy,governance}=L.decodeBackup(snap.data());
  if(snap.data().sha256!==plan.expectedSha256)throw Error('foundation_backup_integrity_failure');
  const current=await readSettingsTx(tx,db);
  const currentPolicy=policy?P.fromSnapshot(await tx.get(P.ref(db))):undefined;
  const currentGovernance=governance?G.fromSnapshot(await tx.get(G.ref(db))):undefined;
  if(policy&&plan.expectedCurrentSha256===undefined)throw Error('invalid_restore_preview_required');
  if(plan.expectedCurrentSha256!==undefined&&L.snapshotHash(current,currentPolicy,currentGovernance)!==plan.expectedCurrentSha256)throw Error('invalid_restore_preview_conflict');
  if(governance?.approvalStageUids){if(typeof lookupOwner!=='function')throw Error('invalid_governance_stage_owner_lookup');for(const uid of governance.approvalStageUids.flatMap(g=>g.uids))G.assertLive(uid,await lookupOwner(uid));}
  if(policy){
   if(currentPolicy.revision===Number.MAX_SAFE_INTEGER)throw Error('invalid_foundation_policy_conflict');
   const next={...policy,revision:currentPolicy.revision+1};
   tx.set(P.ref(db),{...next,updatedBy:actor,updatedAt:timestamp()});
   tx.create(db.collection('foundation_audit').doc(),{actor,action:'participation_operations_policy_restored',target:'participation_operations',before:currentPolicy,after:next,revision:next.revision,createdAt:timestamp()});
  }
  if(governance){
   if(currentGovernance.revision===Number.MAX_SAFE_INTEGER)throw Error('invalid_governance_policy_conflict');
   const next={...governance,revision:currentGovernance.revision+1};
   tx.set(G.ref(db),{...next,updatedBy:actor,updatedAt:timestamp()});
   tx.create(db.collection('foundation_audit').doc(),{actor,action:'incident_governance_policy_restored',target:'incident_governance',before:currentGovernance,after:next,revision:next.revision,createdAt:timestamp()});
  }
  for(const [key,value] of Object.entries(settings))tx.set(db.collection('foundation_settings').doc(key),{value,updatedBy:actor,updatedAt:timestamp()});
  tx.update(operation,{status:'completed',completedAtMs:now(),updatedAtMs:now()});
  tx.create(audit,{actor,action:'settings_backup_restored',target:plan.snapshotId,createdAt:timestamp()});
  return {restored:true,operationId:operation.id,settingsCount:Object.keys(settings).length,...(policy?{includesPolicy:true}:{}),...(governance?{includesGovernance:true}:{})};
 });
}
// Ambiguous transport failures must not overwrite a completed journal.
async function markRestoreFailed({db,operation,now=Date.now}){
 return db.runTransaction(async tx=>{
  const snap=await tx.get(operation);
  if(!snap.exists||snap.data().kind!=='settings_restore'||snap.data().status!=='pending')return false;
  const time=now();tx.update(operation,{status:'failed',failedAtMs:time,updatedAtMs:time});return true;
 });
}
module.exports={readSettingsTx,createSettingsBackup,commitSettingsRestore,markRestoreFailed};
