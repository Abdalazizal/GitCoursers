'use strict';
/** Cohort/global provenance epochs. Writers bump in the SAME transaction as
 * official/training changes, so scans become stale at commit, not at poll time.
 */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const Receipt=require('./academy_prerequisite_receipt.cjs');
const active=new WeakMap();
const suffix=cohort=>cohort?'c_'+createHash('sha256').update(cohort).digest('hex').slice(0,48):'global';
function ref(root,cohort){return root.collection('academy_prerequisite_evidence_epochs').doc(suffix(cohort));}
async function one(tx,root,cohort){
  const id=suffix(cohort),snap=await tx.get(ref(root,cohort));
  if(!snap.exists)return 0;
  const row=snap.data();
  if(!row||row.recordId!==id||row.institutionId!==root.id||
    row.cohortId!==(cohort||'')||!Number.isSafeInteger(row.revision)||row.revision<1)
    throw Error('prerequisite_evidence_epoch_corrupt');
  const audit=await tx.get(root.collection('academy_prerequisite_evidence_epoch_audit').doc(`${id}_r${row.revision}`));
  if(!audit.exists||audit.data()?.recordId!==id||audit.data()?.revision!==row.revision||
    audit.data()?.digest!==Receipt.digest(row))throw Error('prerequisite_evidence_epoch_audit_failed');
  return row.revision;
}
async function read(tx,root,cohort){
  return {prerequisiteGlobalEpoch:await one(tx,root,''),
    prerequisiteCohortEpoch:await one(tx,root,cohort)};
}
async function bump(tx,root,cohort,stamp=()=>null){
  if(cohort)L.identifier(cohort);
  const id=suffix(cohort),identifier=`${root.id}:${id}`;
  let seen=active.get(tx);
  if(!seen){seen=new Set();active.set(tx,seen);}
  if(seen.has(identifier))return false;
  const old=await one(tx,root,cohort),next={recordId:id,
    institutionId:root.id,cohortId:cohort||'',revision:old+1};
  if(old)tx.set(ref(root,cohort),{...next,updatedAt:stamp()});
  else tx.create(ref(root,cohort),{...next,createdAt:stamp(),updatedAt:stamp()});
  tx.create(root.collection('academy_prerequisite_evidence_epoch_audit').doc(`${id}_r${next.revision}`),{
    recordId:id,revision:next.revision,digest:Receipt.digest(next),action:'source_changed',at:stamp()});
  seen.add(identifier);return true;
}
module.exports={read,one,bump,suffix};
