'use strict';
/** Atomic small-batch imports and retirement; no client-side direct writes. */
const Logic=require('./academy_prerequisite_logic.cjs');
const Access=require('./academy_prerequisite_access.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const {source,refs}=require('./academy_prerequisite_transaction.cjs');
const MAX_BATCH=8;
function validateItems(items){
  if(!Array.isArray(items)||items.length<1||items.length>MAX_BATCH)
    throw Error('prerequisite_batch_size_invalid');
  const ids=new Set(),targets=new Set();
  return items.map(row=>{
    if(!row||typeof row!=='object'||Array.isArray(row)||
      Object.keys(row).some(k=>!['policyId','profile'].includes(k)))
      throw Error('prerequisite_batch_entry_invalid');
    const policyId=Logic.policyId(row.policyId),profile=Logic.profile(row.profile);
    if(ids.has(policyId))throw Error('prerequisite_batch_duplicate_id');
    ids.add(policyId);
    const key=JSON.stringify([profile.targetType,profile.targetId,profile.cohortId]);
    if(targets.has(key))throw Error('prerequisite_batch_duplicate_target');
    targets.add(key);
    if(profile.replacesPolicyId)throw Error('prerequisite_batch_replacement_requires_review');
    return {policyId,profile};
  });
}
function validateRetire(items){
  if(!Array.isArray(items)||items.length<1||items.length>MAX_BATCH)
    throw Error('prerequisite_batch_size_invalid');
  const seen=new Set();return items.map(row=>{
    if(!row||typeof row!=='object'||Array.isArray(row)||
      Object.keys(row).some(k=>!['policyId','expectedRevision'].includes(k)))
      throw Error('prerequisite_batch_entry_invalid');
    const id=Logic.policyId(row.policyId);
    if(seen.has(id))throw Error('prerequisite_batch_duplicate_id');seen.add(id);
    if(!Number.isSafeInteger(row.expectedRevision)||row.expectedRevision<1)
      throw Error('prerequisite_batch_revision_invalid');
    return {policyId:id,expectedRevision:row.expectedRevision};
  });
}
async function run({db,input,auth,serverTimestamp=()=>null}){
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId),
    role=L.member(auth,inst);
  if(role==='student')throw Error('permission_denied');
  const retire=input.action==='batchRetire',items=retire?
    validateRetire(input.items):validateItems(input.items);
  const why=retire?input.reason:'';
  if(retire&&(role!=='admin'||typeof why!=='string'||why.trim().length<8||why.length>400))
    throw Error('prerequisite_batch_retire_reason_required');
  const root=db.collection('institutions').doc(inst),c=refs(root);
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    await Cohort.permission(tx,root,anc,auth,retire?'approve':'edit');
    if(retire){
      const previous=[];
      for(const item of items){
        const old=await Access.policyRecord(tx,root,item.policyId,courseId);
        if(!old||old.status!=='published'||old.ownerUid===auth.uid||
          old.revision!==item.expectedRevision)throw Error('prerequisite_batch_retire_conflict');
        previous.push(old);
      }
      const result=[];
      for(const old of previous){
        const next={...old,status:'retired',revision:old.revision+1,
          reviewerUid:auth.uid,decisionReason:why.trim(),updatedAt:serverTimestamp()};
        tx.set(c.policies.doc(old.policyId),next);
        tx.create(c.audit.doc(`${old.policyId}_r${next.revision}`),{
          policyId:old.policyId,recordId:null,revision:next.revision,
          digest:Logic.digest(next),action:'batchRetire',actorUid:auth.uid,
          snapshot:Logic.publicRow(next),at:serverTimestamp(),schemaVersion:1});
        result.push({policyId:old.policyId,revision:next.revision});
      }
      return {items:result,retired:result.length,atomic:true};
    }
    const existing=await tx.get(c.policies.where('courseId','==',courseId).limit(101));
    if(existing.size+items.length>100)throw Error('prerequisite_course_policy_limit');
    const prior=[];
    for(const item of items){
      const snap=await tx.get(c.policies.doc(item.policyId));
      if(snap.exists)throw Error('prerequisite_batch_policy_id_exists');
      await source(tx,root,anc,item.profile);
      prior.push(item);
    }
    // Preview must be read-only, but must do the exact same validation as creation.
    if(input.action==='batchPreview')return {valid:prior.length,
      items:prior.map(x=>({policyId:x.policyId,title:x.profile.title,
        targetType:x.profile.targetType,targetId:x.profile.targetId,
        conditionCount:x.profile.conditions.length})),
      previewOnly:true,doesNotGrantAccess:true};
    const result=[];
    for(const {policyId,profile} of prior){
      const next={...profile,policyId,institutionId:inst,courseId,status:'draft',
        revision:1,ownerUid:auth.uid,reviewerUid:null,
        createdAt:serverTimestamp(),updatedAt:serverTimestamp()};
      tx.create(c.policies.doc(policyId),next);
      tx.create(c.audit.doc(`${policyId}_r1`),{
        policyId,recordId:null,revision:1,digest:Logic.digest(next),
        action:'batchCreateDrafts',actorUid:auth.uid,
        snapshot:Logic.publicRow(next),at:serverTimestamp(),schemaVersion:1});
      result.push({policyId,revision:1});
    }
    return {items:result,created:result.length,atomic:true,
      status:'draft',requiresIndependentApproval:true};
  });
}
module.exports={run,validateItems,validateRetire,MAX_BATCH};
