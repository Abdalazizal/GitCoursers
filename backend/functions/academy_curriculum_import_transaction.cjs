'use strict';
const Logic=require('./academy_curriculum_import_logic.cjs');
const Workflow=require('./academy_workflow_logic.cjs');
const Specialized=require('./academy_curriculum_import_specialized.cjs');
const {saveCatalogDraft}=require('./academy_workflow_transaction.cjs');
const TTL=7*24*60*60*1000;
const EDIT=new Set(['preview','start','submit','status','advance','cancel']);
const REVIEW=new Set(['approve','reject']);
function reason(value){
  if(typeof value!=='string'||value.trim().length<8||value.length>400)
    throw Error('curriculum_import_reason_required');
  return value.trim();
}
async function run({db,auth,input,now=()=>new Date(),serverTimestamp=()=>null}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
      Buffer.byteLength(JSON.stringify(input))>Logic.MAX_REQUEST_BYTES+20000)
    throw Error('curriculum_import_invalid_request');
  if(String(input.action||'').startsWith('job'))
    return require('./academy_curriculum_import_jobs.cjs').run({db,auth,input,now,serverTimestamp});
  const action=input.action,inst=input.institutionId,batchId=input.batchId;
  if(!EDIT.has(action)&&!REVIEW.has(action))throw Error('curriculum_import_invalid_action');
  const uid=Workflow.assertActor(auth,inst,REVIEW.has(action)?'review':'edit');
  const ownerUid=input.ownerUid||uid;
  if(!Logic.ID.test(ownerUid)||!Logic.ID.test(batchId||''))
    throw Error('curriculum_import_invalid_identity');
  if(uid!==ownerUid&&auth.token.role!=='admin')throw Error('permission_denied');
  const key=Logic.batchKey(inst,ownerUid,batchId);
  const root=db.collection('institutions').doc(inst),ref=root.collection('academy_curriculum_import_batches').doc(key),
    receipts=root.collection('academy_curriculum_import_receipts');
  const stamp=now().getTime();
  return db.runTransaction(async tx=>{
    const snapshot=await tx.get(ref),old=snapshot.exists?Logic.validateStored(snapshot.data(),key):null;
    if(old){
      const receipt=await tx.get(receipts.doc(`${key}_r${old.revision}`));
      if(!receipt.exists||receipt.data()?.digest!==Logic.seal(old)||
          receipt.data()?.recordId!==key||receipt.data()?.revision!==old.revision)
        throw Error('curriculum_import_audit_failed');
    }
    if(action==='preview'){
      const rows=Logic.records(input.records,inst);
      const conflicts=[],blockedParents=[];
      for(const row of rows){
        const target=Specialized.TYPES.has(row.type)?
          await Specialized.targetExists(tx,root,row):
          (await tx.get(root.collection('academy_catalog').doc(row.recordId))).exists;
        if(target)conflicts.push(row.recordId);
        if(!Specialized.TYPES.has(row.type)&&Workflow.requiredParentType(row.type)){
          const parent=await tx.get(root.collection('academy_catalog').doc(row.parentId));
          if(!parent.exists||parent.data()?.status!=='published'||
              parent.data()?.institutionId!==inst||
              parent.data()?.type!==Workflow.requiredParentType(row.type))
            blockedParents.push(row.recordId);
        }
      }
      return {preview:{total:rows.length,conflicts,awaitingPublishedParent:blockedParents,
        previewOnly:true,createsDraftsOnly:true,requiresIndependentApproval:true}};
    }
    if(action==='start'){
      if(old)throw Error('curriculum_import_batch_exists');
      if(uid!==ownerUid)throw Error('permission_denied');
      const rows=Logic.records(input.records,inst);
      const sourceLabel=input.sourceLabel;
      if(typeof sourceLabel!=='string'||!sourceLabel.trim()||sourceLabel.length>150)
        throw Error('curriculum_import_invalid_source');
      for(const row of rows){
        const exists=Specialized.TYPES.has(row.type)?await Specialized.targetExists(tx,root,row):
          (await tx.get(root.collection('academy_catalog').doc(row.recordId))).exists;
        if(exists)throw Error('curriculum_import_target_exists');
      }
      const next={recordId:key,institutionId:inst,ownerUid:uid,batchId,
        sourceLabel:sourceLabel.trim(),sourceDigest:Logic.digest(rows),
        records:rows,recordsDigest:Logic.digest(rows),status:'staged',
        revision:1,cursor:0,reviewerUid:null,expiresAt:stamp+TTL};
      persist(next);return {batch:Logic.publicRow(next)};
    }
    if(!old)throw Error('curriculum_import_batch_not_found');
    if(old.expiresAt<=stamp)throw Error('curriculum_import_expired');
    if(action==='status')return {batch:Logic.publicRow(old)};
    if(input.expectedRevision!==old.revision)throw Error('revision_conflict');
    const next={...old,revision:old.revision+1};
    if(action==='submit'){
      if(uid!==old.ownerUid||old.status!=='staged')throw Error('curriculum_import_invalid_transition');
      next.status='submitted';
    }else if(action==='approve'||action==='reject'){
      if(old.status!=='submitted'||uid===old.ownerUid)throw Error('separation_of_duties');
      next.status=action==='approve'?'approved':'rejected';
      next.reviewReason=reason(input.reason);
      next.reviewerUid=uid;
    }else if(action==='cancel'){
      if(!['staged','submitted','approved'].includes(old.status)||
          (uid!==old.ownerUid&&auth.token.role!=='admin'))
        throw Error('curriculum_import_invalid_transition');
      next.status='cancelled';
    }else if(action==='advance'){
      if(uid!==old.ownerUid||!['approved','applying'].includes(old.status))
        throw Error('curriculum_import_invalid_transition');
      if(!old.reviewerUid||old.reviewerUid===uid)throw Error('separation_of_duties');
      const row=old.records[old.cursor];
      if(!row)throw Error('curriculum_import_already_complete');
      // Prevent any silent edits even if a catalog record appeared after staging.
      const exists=Specialized.TYPES.has(row.type)?await Specialized.targetExists(tx,root,row):
        (await tx.get(root.collection('academy_catalog').doc(row.recordId))).exists;
      if(exists)throw Error('curriculum_import_target_exists');
      // Reuse the actual catalog authoring transaction. Parent MUST already
      // be published by independent review, so a staged multi-level tree may
      // pause between tiers without falsely completing its import.
      const bridged={collection:name=>db.collection(name),runTransaction:fn=>fn(tx)};
      const result=Specialized.TYPES.has(row.type)?
        await Specialized.apply({db,tx,root,row,auth,serverTimestamp}):
        await saveCatalogDraft({db:bridged,auth,input:{...row,
          institutionId:inst,status:'draft',expectedRevision:0},serverTimestamp});
      if(!Specialized.TYPES.has(row.type)&&(result.revision!==1||result.status!=='draft'))
        throw Error('curriculum_import_catalog_write_failed');
      next.lastHandoff=Specialized.TYPES.has(row.type)?result:null;
      next.cursor=old.cursor+1;
      next.status=next.cursor===old.records.length?'completed':'applying';
      next.lastCreatedId=row.recordId;
    }
    persist(next);
    return {batch:Logic.publicRow(next),
      ...(action==='advance'?{createdId:next.lastCreatedId,
        handoff:next.lastHandoff}: {})};
    function persist(row){
      const toStore={...row,updatedAt:serverTimestamp(),
        ...(old?{}:{createdAt:serverTimestamp()})};
      if(old)tx.set(ref,toStore);else tx.create(ref,toStore);
      tx.create(receipts.doc(`${key}_r${row.revision}`),{
        recordId:key,institutionId:inst,revision:row.revision,
        digest:Logic.seal(row),actorUid:uid,action,at:serverTimestamp()});
    }
  });
}
module.exports={run,reason,TTL};
