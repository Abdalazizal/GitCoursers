'use strict';
const {txAll}=require('./tx_all.cjs');
const crypto=require('node:crypto');
const Base=require('./academy_curriculum_workspace_logic.cjs');
const L=require('./academy_curriculum_storage_logic.cjs');

/** Immutable Storage payloads + Firestore compare-and-set metadata.
 *  Large bytes NEVER enter Firestore, nor any Firestore transaction.
 *  Published academy_catalog is not touched by any action.
 */
async function run({db,bucket,auth,input,now=()=>Date.now(),serverTimestamp=()=>new Date()}){
  const inst=input.institutionId,uid=Base.verifyAuth(auth,inst),action=input.action;
  const root=db.collection('institutions').doc(inst);
  const v2=root.collection('academy_curriculum_storage_heads').doc(uid);
  const legacy=root.collection('academy_curriculum_workspaces').doc(uid);
  const backups=root.collection('academy_curriculum_storage_versions');
  const oldBackups=root.collection('academy_curriculum_workspace_backups');
  const transfers=root.collection('academy_curriculum_storage_transfers');
  const assets=root.collection('academy_curriculum_storage_assets');
  const stamp=()=>serverTimestamp();
  const getState=async tx=>{
    const [h,o]=await txAll([tx.get(v2),tx.get(legacy)]);
    if(h.exists){L.assertOwner(h.data(),uid,inst);return {row:h.data(),revision:h.data().revision,legacy:null};}
    if(o.exists){L.assertOwner(o.data(),uid,inst);
      if(Base.digest(o.data().bundle)!==o.data().digest)throw Error('workspace_integrity_failed');
      return {row:o.data(),revision:o.data().revision,legacy:o.data()};}
    return {row:null,revision:0,legacy:null};
  };
  if(action==='head'){
    const h=await v2.get();if(h.exists){L.assertOwner(h.data(),uid,inst);return L.descriptor(h.data());}
    const old=await legacy.get();if(!old.exists)return L.descriptor(null);
    L.assertOwner(old.data(),uid,inst);
    if(Base.digest(old.data().bundle)!==old.data().digest)throw Error('workspace_integrity_failed');
    return L.descriptor({...old.data(),mode:'legacy'});
  }
  if(action==='history'){
    const h=await v2.get(),old=await legacy.get();
    if(h.exists)L.assertOwner(h.data(),uid,inst);
    if(old.exists)L.assertOwner(old.data(),uid,inst);
    const revision=L.currentRevision(h.exists?h.data():null,old.exists?old.data():null);
    return {revision,items:revision?Array.from({length:Math.min(12,revision)},(_,i)=>revision-i):[]};
  }
  if(action==='start'){
    const check=L.validateReservation(input);
    const id=crypto.randomBytes(18).toString('base64url');
    const ref=transfers.doc(id);
    const objectPath=L.pathFor(inst,uid,input.kind,id);
    const result=await db.runTransaction(async tx=>{
      const state=await getState(tx);
      if(check.kind==='snapshot'&&state.revision!==input.expectedRevision)throw Error('revision_conflict');
      const day=new Date(now()).toISOString().slice(0,10);
      const quota=root.collection('academy_curriculum_storage_quotas').doc(`${uid}_${day}`);
      const q=await tx.get(quota),counts=q.exists?q.data():{};
      const field=check.kind==='snapshot'?'snapshots':'assets',limit=check.kind==='snapshot'?30:80;
      if((counts[field]||0)>=limit)throw Error('sync_upload_quota_exceeded');
      tx.set(quota,{...counts,ownerUid:uid,day,[field]:(counts[field]||0)+1,updatedAt:stamp()});
      tx.create(ref,{transferId:id,institutionId:inst,ownerUid:uid,kind:check.kind,
        status:'reserved',expectedRevision:input.expectedRevision??null,
        fileName:check.kind==='asset'?input.fileName:null,
        sha256:input.sha256,sizeBytes:input.sizeBytes,mimeType:input.mimeType,
        objectPath,createdAt:stamp(),expiresAt:new Date(now()+L.UPLOAD_TTL_MS)});
      return {transferId:id,storagePath:objectPath,expiresAt:new Date(now()+L.UPLOAD_TTL_MS).toISOString()};
    });
    return result;
  }
  if(action==='finish'){
    const id=input.transferId;
    if(!L.ID.test(id||''))throw Error('sync_invalid_transfer_id');
    const ref=transfers.doc(id),item=await ref.get();
    if(!item.exists)throw Error('sync_upload_missing');
    const reserved=item.data();L.assertOwner(reserved,uid,inst);
    if(reserved.status==='committed')return {revision:reserved.committedRevision??null,
      assetId:reserved.kind==='asset'?id:null,unchanged:true,workspaceOnly:true};
    if(reserved.status!=='reserved'||L.epoch(reserved.expiresAt)<now())throw Error('sync_upload_expired');
    const object=bucket.file(reserved.objectPath);
    const [metaResult,dataResult]=await txAll([object.getMetadata(),object.download()]);
    const metadata=metaResult[0],data=dataResult[0];
    const content=L.verifyObject({metadata,data,reservation:reserved});
    // Asset manifests are immutable and must belong to this same employee.
    // Do not turn a user-supplied media reference into an approved attachment.
    if(reserved.kind==='snapshot'&&content.assets.length){
      for(let i=0;i<content.assets.length;i+=70){
        const block=content.assets.slice(i,i+70);
        const docs=await db.getAll(...block.map(a=>assets.doc(a.assetId)));
        for(let j=0;j<block.length;j++){
          const row=docs[j].exists?docs[j].data():null;
          L.assertOwner(row,uid,inst);
          if(row.status!=='ready'||row.sha256!==block[j].sha256||
             row.mimeType!==block[j].mimeType)throw Error('sync_unverified_asset_reference');
        }
      }
    }

    if(reserved.kind==='asset'){
      return db.runTransaction(async tx=>{
        const current=await tx.get(ref),previous=current.exists?current.data():null;
        L.assertOwner(previous,uid,inst);
        if(previous.status!=='reserved')throw Error('sync_upload_already_used');
        if(L.epoch(previous.expiresAt)<now())throw Error('sync_upload_expired');
        const row={assetId:id,ownerUid:uid,institutionId:inst,objectPath:reserved.objectPath,
          fileName:reserved.fileName,mimeType:reserved.mimeType,sha256:reserved.sha256,
          sizeBytes:reserved.sizeBytes,status:'ready',createdAt:stamp(),workspaceOnly:true};
        tx.create(assets.doc(id),row);
        tx.set(ref,{...previous,status:'committed',committedAt:stamp()});
        return {assetId:id,storagePath:row.objectPath,fileName:row.fileName,
          mimeType:row.mimeType,sha256:row.sha256,sizeBytes:row.sizeBytes,workspaceOnly:true};
      });
    }
    return db.runTransaction(async tx=>{
      const [latest,state]=await txAll([tx.get(ref),getState(tx)]);
      if(!latest.exists)throw Error('sync_upload_missing');
      const row=latest.data();L.assertOwner(row,uid,inst);
      if(row.status!=='reserved'||L.epoch(row.expiresAt)<now())throw Error('sync_upload_expired');
      if(state.revision!==row.expectedRevision)throw Error('revision_conflict');
      const next=state.revision+1;
      const head={revision:next,mode:'storage',ownerUid:uid,institutionId:inst,
        objectPath:reserved.objectPath,sha256:content.bundleSha,sizeBytes:reserved.sizeBytes,
        nodeCount:content.nodeCount,linkCount:content.linkCount,
        basedOnRevision:state.revision,updatedAt:stamp(),workspaceOnly:true};
      tx.set(v2,head);
      tx.create(backups.doc(`${uid}_r${next}`),head);
      tx.set(ref,{...row,status:'committed',committedAt:stamp(),committedRevision:next});
      return {revision:next,sha256:head.sha256,storagePath:head.objectPath,
        sizeBytes:head.sizeBytes,workspaceOnly:true};
    });
  }
  if(action==='restore'){
    const expected=input.expectedRevision,target=input.restoreRevision;
    if(!Number.isSafeInteger(expected)||expected<1||!Number.isSafeInteger(target)||target<1||target>expected)
      throw Error('revision_conflict');
    return db.runTransaction(async tx=>{
      const state=await getState(tx);
      if(expected!==state.revision)throw Error('revision_conflict');
      const [saved,old]=await txAll([
        tx.get(backups.doc(`${uid}_r${target}`)),tx.get(oldBackups.doc(`${uid}_r${target}`))]);
      let original;
      if(saved.exists){original=saved.data();L.assertOwner(original,uid,inst);}
      else if(old.exists){const oldrow=old.data();L.assertOwner(oldrow,uid,inst);
        if(Base.digest(oldrow.bundle)!==oldrow.digest)throw Error('workspace_integrity_failed');
        original={mode:'legacy',bundle:oldrow.bundle,digest:oldrow.digest};}
      else throw Error('sync_restore_unavailable');
      const next=state.revision+1;
      const restored={...original,revision:next,ownerUid:uid,institutionId:inst,
        basedOnRevision:target,updatedAt:stamp(),workspaceOnly:true};
      tx.set(v2,restored);tx.create(backups.doc(`${uid}_r${next}`),restored);
      return {revision:next,workspaceOnly:true,restoredFrom:target};
    });
  }
  if(action==='assets'){
    const list=await assets.where('ownerUid','==',uid).limit(100).get();
    return {items:list.docs.filter(d=>d.data().institutionId===inst&&d.data().status==='ready')
      .map(d=>{const r=d.data();return {assetId:r.assetId,fileName:r.fileName,
        mimeType:r.mimeType,sha256:r.sha256,sizeBytes:r.sizeBytes,storagePath:r.objectPath};})};
  }
  if(action==='cancel'){
    const id=input.transferId;
    if(!L.ID.test(id||''))throw Error('sync_invalid_transfer_id');
    const ref=transfers.doc(id);const item=await ref.get();
    if(!item.exists)throw Error('sync_upload_missing');
    const row=item.data();L.assertOwner(row,uid,inst);
    if(row.status!=='reserved')throw Error('sync_cannot_cancel_committed');
    await db.runTransaction(async tx=>{
      const latest=await tx.get(ref);
      if(!latest.exists||latest.data().status!=='reserved')throw Error('sync_cannot_cancel_committed');
      tx.set(ref,{...latest.data(),status:'cancelled',cancelledAt:stamp()});
    });
    await bucket.file(row.objectPath).delete({ignoreNotFound:true});
    return {cancelled:true};
  }
  throw Error('sync_invalid_action');
}
module.exports={run};
