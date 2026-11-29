'use strict';
/** Student assets are released only after fresh enrollment + unit gate proofs.
 * Signed URLs expire in 60 seconds and are never saved or added to catalog data.
 */
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const G=require('./academy_unit_availability_logic.cjs');
const Asset=require('./academy_lesson_assets_logic.cjs');
const Policy=require('./academy_learning_hall_policy_transaction.cjs');
const PolicyLogic=require('./academy_learning_hall_policy_logic.cjs');
async function studentAssets({db,storage,input,auth,now=()=>new Date()}){
  const inst=G.identifier(input?.institutionId,G.INST);
  L.member(auth,inst,['student']);
  const lessonId=G.identifier(input?.lessonId),cohortId=G.identifier(input?.cohortId);
  const action=input?.action;
  if(!['list','download'].includes(action))throw Error('invalid_asset_access_action');
  const assetId=action==='download'?G.identifier(input.assetId):null;
  if(assetId&&!/^a_[A-Za-z0-9_-]{22}$/.test(assetId))throw Error('invalid_asset_identifier');
  const ctx=T.context(db,inst);
  const result=await db.runTransaction(async tx=>{
    const anc=await T.ancestry(tx,ctx.root,inst,lessonId);
    await T.learner(tx,ctx,auth,anc,cohortId); // admission, live registration, gate, prior completion
    const policy=await Policy.getEffective(tx,ctx.root,inst,anc.course.recordId,lessonId);
    const assets=ctx.root.collection('academy_lesson_assets');
    if(action==='list'){
      const cursor=input.cursor==null?null:G.identifier(input.cursor),PAGE=20;
      let q=assets.where('lessonId','==',lessonId).where('status','==','published')
        .orderBy('__name__');
      if(cursor)q=q.startAfter(cursor);
      const snap=await tx.get(q.limit(PAGE+1)),docs=snap.docs.slice(0,PAGE),items=[];
      for(const doc of docs){
        const r=doc.data();
        if(r.recordId!==doc.id||r.institutionId!==inst||r.lessonId!==lessonId||
          r.status!=='published')throw Error('asset_integrity_failed');
        Asset.storagePath(r);
        items.push({recordId:r.recordId,institutionId:inst,lessonId,status:r.status,
          filename:r.filename,mimeType:r.mimeType,sizeBytes:r.sizeBytes,sha256:r.sha256});
      }
      return {items,nextCursor:snap.size>PAGE?docs.at(-1).id:null,hasMore:snap.size>PAGE};
    }
    const snap=await tx.get(assets.doc(assetId)),r=snap.exists?snap.data():null;
    if(!r||r.recordId!==assetId||r.institutionId!==inst||r.lessonId!==lessonId||
      r.status!=='published')throw Error('asset_not_published');
    if(!policy.settings.allowDownload||r.sizeBytes>policy.settings.maxFileMiB*1024*1024 ||
      (r.mimeType==='application/pdf'&&!policy.settings.pdfEnabled)||
      (r.mimeType.startsWith('audio/')&&!policy.settings.audioEnabled)||
      (r.mimeType.startsWith('video/')&&!policy.settings.videoEnabled))
      throw Error('learning_hall_file_restricted_by_policy');
    const path=Asset.storagePath(r);
    return {path,sha256:r.sha256,sizeBytes:r.sizeBytes,mimeType:r.mimeType,
      courseId:anc.course.recordId};
  });
  if(action==='list')return {...result,scope:'verified_student_lesson_assets'};
  // Check signed object size/hash against server asset metadata before issuing URL.
  const file=storage.bucket().file(result.path);
  const [meta]=await file.getMetadata();
  if(Number(meta.size)!==result.sizeBytes||meta.contentType!==result.mimeType||
    meta.metadata?.sha256!==result.sha256||
    Object.keys(meta.metadata||{}).some(k=>k.toLowerCase()==='firebasestoragedownloadtokens'&&meta.metadata[k]))
    throw Error('asset_integrity_failed');
  // Daily URL issuance cap. Every issuance re-verifies enrollment and the
  // current approved policy before reserving a single server-side token.
  await db.runTransaction(async tx=>{
    const ctx=T.context(db,inst);
    const anc=await T.ancestry(tx,ctx.root,inst,lessonId);
    await T.learner(tx,ctx,auth,anc,cohortId);
    if(anc.course.recordId!==result.courseId)throw Error('learning_hall_course_mismatch');
    const current=await Policy.getEffective(tx,ctx.root,inst,result.courseId,lessonId);
    const latestSnap=await tx.get(ctx.root.collection('academy_lesson_assets').doc(assetId));
    const latest=latestSnap.exists?latestSnap.data():null;
    if(!latest||latest.status!=='published'||latest.recordId!==assetId||
      latest.institutionId!==inst||latest.lessonId!==lessonId||
      latest.sha256!==result.sha256||latest.sizeBytes!==result.sizeBytes||
      latest.mimeType!==result.mimeType||Asset.storagePath(latest)!==result.path)
      throw Error('asset_changed_during_download');
    if(!current.settings.allowDownload||result.sizeBytes>current.settings.maxFileMiB*1024*1024||
      (latest.mimeType==='application/pdf'&&!current.settings.pdfEnabled)||
      (latest.mimeType.startsWith('audio/')&&!current.settings.audioEnabled)||
      (latest.mimeType.startsWith('video/')&&!current.settings.videoEnabled))
      throw Error('learning_hall_file_restricted_by_policy');
    const day=now().toISOString().slice(0,10);
    const key='lha_'+PolicyLogic.digest([auth.uid,cohortId,lessonId,day]).slice(0,48);
    const quota=ctx.root.collection('academy_learning_hall_download_quotas').doc(key);
    const snap=await tx.get(quota);
    const row=snap.exists?snap.data():null;
    if(row&&(row.ownerUid!==auth.uid||row.cohortId!==cohortId||
      row.lessonId!==lessonId||row.day!==day||!Number.isSafeInteger(row.count)||
      row.count<0||row.count>50))throw Error('learning_hall_download_quota_corrupt');
    const used=row?.count||0;
    if(used>=current.settings.maxDownloads)throw Error('learning_hall_download_limit_reached');
    const next={ownerUid:auth.uid,institutionId:inst,cohortId,lessonId,day,
      count:used+1,scope:'short_lived_link_issuance_not_offline_license'};
    if(row)tx.set(quota,next);else tx.create(quota,next);
  });
  const [url]=await file.getSignedUrl({version:'v4',action:'read',expires:now().getTime()+60000});
  return {url,expiresInSeconds:60,scope:'short_lived_verified_asset_download'};
}
module.exports={studentAssets};
