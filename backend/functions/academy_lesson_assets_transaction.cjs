'use strict';
const {txAll}=require('./tx_all.cjs');
const {validateRequest,storagePath,verifyUploaded,actor,decision,MAX_BYTES}=
  require('./academy_lesson_assets_logic.cjs');
const {auditEvent}=require('./academy_workflow_logic.cjs');
const {publishedParent}=require('./academy_workflow_transaction.cjs');
const INST=/^[A-Za-z0-9_-]{3,80}$/;
const ID=/^a_[A-Za-z0-9_-]{22}$/;
function refs(db,institutionId,assetId) {
  if(!INST.test(institutionId||'')||!ID.test(assetId||''))
    throw new Error('invalid_asset_identifier');
  const root=db.collection('institutions').doc(institutionId);
  return {root,record:root.collection('academy_lesson_assets').doc(assetId)};
}
function audit(tx,root,action,actorUid,before,after,serverTimestamp) {
  tx.create(root.collection('academy_asset_audit').doc(),{
    ...auditEvent(action,actorUid,before,after),
    lessonId:after.lessonId,at:serverTimestamp()});
}
function bearerTokens(metadata) {
  return Object.keys(metadata?.metadata||{}).filter(key=>
    key.toLowerCase()==='firebasestoragedownloadtokens' &&
    metadata.metadata[key]);
}
async function scrubBearerTokens(object,metadata) {
  const keys=bearerTokens(metadata);
  if(keys.length===0)return;
  // Firebase download URLs have long-lived bearer tokens that bypass Rules.
  // Remove SDK-created tokens before promoting an object to review.
  await object.setMetadata({metadata:{...metadata.metadata,
    ...Object.fromEntries(keys.map(key=>[key,null]))}});
  const [after]=await object.getMetadata();
  if(bearerTokens(after).length)throw new Error('asset_token_cleanup_failed');
}
async function prepareAsset({db,input,auth,serverTimestamp}) {
  const profile=validateRequest(input);
  const ownerUid=actor(auth,profile.institutionId,'edit');
  const {root,record}=refs(db,profile.institutionId,profile.recordId);
  return db.runTransaction(async tx=>{
    const [existing,lesson]=await txAll([
      tx.get(record),tx.get(root.collection('academy_catalog').doc(profile.lessonId)),
    ]);
    if(existing.exists)throw new Error('asset_already_reserved');
    const row=lesson.exists?lesson.data():null;
    if(!row||row.type!=='lesson'||row.institutionId!==profile.institutionId||
        row.recordId!==profile.lessonId)throw new Error('lesson_not_found');
    // Bounded scans keep asset storage costs and duplicate reservations explicit.
    const prior=await tx.get(root.collection('academy_lesson_assets')
      .where('lessonId','==',profile.lessonId).limit(81));
    if(prior.size>=80)throw new Error('lesson_asset_limit');
    const next={...profile,ownerUid,status:'reserved',revision:1};
    tx.create(record,{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    audit(tx,root,'prepare',ownerUid,null,next,serverTimestamp);
    return {assetId:profile.recordId,path:storagePath(next),revision:1,status:'reserved'};
  });
}
async function finalizeAsset({db,storage,input,auth,serverTimestamp}) {
  const {root,record}=refs(db,input.institutionId,input.assetId);
  const uid=actor(auth,input.institutionId,'edit');
  const preview=await record.get();
  if(!preview.exists)throw new Error('asset_not_found');
  const previous=preview.data();
  if(previous.ownerUid!==uid||previous.status!=='reserved')
    throw new Error('asset_not_reserved_by_actor');
  const object=storage.bucket().file(storagePath(previous));
  const [metadata]=await object.getMetadata();
  // Admin SDK bypasses Storage Rules. Guard metadata BEFORE loading bytes to
  // avoid unbounded memory/egress if an operator or legacy tool wrote a blob.
  const actualSize=Number(metadata?.size);
  if(!Number.isSafeInteger(actualSize)||actualSize<12||
      actualSize>MAX_BYTES||actualSize!==previous.sizeBytes)
    throw new Error('asset_integrity_failed');
  const [bytes]=await object.download();
  verifyUploaded(previous,metadata,bytes);
  await scrubBearerTokens(object,metadata);
  return db.runTransaction(async tx=>{
    const current=await tx.get(record);
    if(!current.exists)throw new Error('asset_not_found');
    const row=current.data();
    if(row.status!=='reserved'||row.revision!==previous.revision||
        row.sha256!==previous.sha256||row.ownerUid!==uid)
      throw new Error('revision_conflict');
    const next={...row,status:'submitted',revision:row.revision+1};
    tx.update(record,{status:'submitted',revision:next.revision,
      updatedAt:serverTimestamp()});
    audit(tx,root,'finalize',uid,row,next,serverTimestamp);
    return {assetId:row.recordId,status:'submitted',revision:next.revision};
  });
}
async function reviewAsset({db,input,auth,serverTimestamp}) {
  const {root,record}=refs(db,input.institutionId,input.assetId);
  return db.runTransaction(async tx=>{
    const snapshot=await tx.get(record);
    if(!snapshot.exists)throw new Error('asset_not_found');
    const previous=snapshot.data();
    const next=decision(auth,previous,input);
    if(input.action==='approve') {
      const lesson=await tx.get(root.collection('academy_catalog').doc(next.lessonId));
      const row=lesson.exists?lesson.data():null;
      if(!row||row.type!=='lesson'||row.status!=='published'||
          row.institutionId!==next.institutionId||row.recordId!==next.lessonId)
        throw new Error('lesson_not_published');
      await publishedParent(tx,root,row);
    }
    tx.update(record,{status:next.status,revision:next.revision,
      reviewerUid:next.reviewerUid,reviewReason:next.reviewReason,
      updatedAt:serverTimestamp()});
    audit(tx,root,input.action,auth.uid,previous,next,serverTimestamp);
    return {assetId:next.recordId,status:next.status,revision:next.revision};
  });
}
module.exports={prepareAsset,finalizeAsset,reviewAsset};
