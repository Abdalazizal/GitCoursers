'use strict';
/** Resumable creation of lesson drafts from a validated JSON curriculum.
 * Each advance commits exactly ONE governed lesson and one checkpoint in the
 * same Firestore transaction. Failure never reports the entire batch complete.
 * IDs are deliberate; no replacing existing lessons and no auto-publication.
 */
const crypto=require('node:crypto');
const S=require('./academy_lesson_studio_logic.cjs');
const U=require('./academy_units_logic.cjs');
const W=require('./academy_workflow_logic.cjs');
const Studio=require('./academy_lesson_studio_transaction.cjs');
const {saveCatalogDraft}=require('./academy_workflow_transaction.cjs');
const MAX=20,MAX_BYTES=230000,TTL=7*24*3600*1000;
function hash(data){return crypto.createHash('sha256').update(JSON.stringify(data)).digest('hex');}
function key(inst,course,uid,batch){return crypto.createHash('sha256')
  .update(`${U.identifier(inst,U.INST)}|${U.identifier(course)}|${U.identifier(uid)}|${U.identifier(batch)}`)
  .digest('hex');}
function validate(rows,course){
  if(!Array.isArray(rows)||rows.length<1||rows.length>MAX||
     JSON.stringify(rows).length>MAX_BYTES)throw Error('lesson_import_size_limit');
  const ids=new Set(),positions=new Set();
  return rows.map(row=>{
    if(!row||typeof row!=='object'||Array.isArray(row)||
      !U.ID.test(row.recordId||'')||ids.has(row.recordId)||
      typeof row.title!=='string'||row.title.trim().length<2||row.title.length>180||
      typeof row.description!=='string'||row.description.length>2000)
      throw Error('lesson_import_invalid_item');
    ids.add(row.recordId);
    const safe={recordId:row.recordId,title:row.title.trim(),
      description:row.description,unitId:row.unitId||'',sequence:row.sequence??0,
      durationSeconds:row.durationSeconds??0,
      prerequisites:row.prerequisites||[],contentBlocks:row.contentBlocks||[]};
    W.lessonProfile(safe);
    if(safe.unitId&&!course.outline.some(x=>x.id===safe.unitId))
      throw Error('lesson_import_unknown_unit');
    if(safe.unitId&&safe.sequence){
      const position=`${safe.unitId}|${safe.sequence}`;
      if(positions.has(position))throw Error('lesson_import_duplicate_sequence');
      positions.add(position);
    }
    return safe;
  });
}
function proof(row){const {createdAt,updatedAt,...copy}=row;return hash(copy);}
function check(row,id,inst,course,uid,batch){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.courseId!==course||
    row.ownerUid!==uid||row.batchId!==batch||
    !['running','completed'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.cursor)||row.cursor<0||
    !Array.isArray(row.items)||row.items.length<1||row.items.length>MAX||
    row.cursor>row.items.length||
    (row.status==='completed'&&row.cursor!==row.items.length)||
    !Number.isSafeInteger(row.courseRevision)||row.courseRevision<1||
    !Number.isSafeInteger(row.expiresAt)||row.expiresAt<=0||
    typeof row.itemsDigest!=='string'||row.itemsDigest!==hash(row.items))
    throw Error('lesson_import_integrity_failed');
  return row;
}
function publicRow(row){return {batchId:row.batchId,revision:row.revision,
  status:row.status,processed:row.cursor,total:row.items.length,
  expiresAt:row.expiresAt,scope:'review_required_lesson_drafts_no_auto_publication'};}
async function run({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  const {inst,courseId}=S.actor(input,auth),batchId=U.identifier(input.batchId),
    op=input.operation;
  if(!['start','advance','status'].includes(op))throw Error('invalid_lesson_import_action');
  const c=Studio.ctx(db,inst),rows=c.root.collection('academy_lesson_import_batches'),
    receipts=c.root.collection('academy_lesson_import_receipts'),
    id=key(inst,courseId,auth.uid,batchId);
  return db.runTransaction(async tx=>{
    const anc=await Studio.authorization(tx,c,auth,courseId,true);
    const ref=rows.doc(id),snap=await tx.get(ref),old=snap.exists?
      check(snap.data(),id,inst,courseId,auth.uid,batchId):null;
    if(old){const receipt=await tx.get(receipts.doc(`${id}_r${old.revision}`));
      if(!receipt.exists||receipt.data().recordId!==id||
        receipt.data().revision!==old.revision||receipt.data().digest!==proof(old))
        throw Error('lesson_import_receipt_invalid');}
    const timestamp=now().getTime();
    if(op==='start'){
      if(old)throw Error('lesson_import_batch_exists');
      if(input.expectedCourseRevision!==anc.course.revision)
        throw Error('revision_conflict');
      const items=validate(input.lessons,anc.course);
      const next={recordId:id,institutionId:inst,courseId,ownerUid:auth.uid,
        batchId,courseRevision:anc.course.revision,items,
        itemsDigest:hash(items),revision:1,cursor:0,status:'running',
        expiresAt:timestamp+TTL};
      persist(next);return {batch:publicRow(next)};
    }
    if(!old)throw Error('lesson_import_batch_not_found');
    if(old.expiresAt<=timestamp)throw Error('lesson_import_expired');
    if(old.courseRevision!==anc.course.revision)throw Error('lesson_import_course_changed');
    if(op==='status')return {batch:publicRow(old)};
    if(input.expectedRevision!==old.revision)throw Error('revision_conflict');
    if(old.status!=='running')throw Error('lesson_import_already_finished');
    const data=old.items[old.cursor];
    // Workflow verifies target absence, all publication rules, unique sequence
    // and source epochs; a single failed item rolls back its checkpoint.
    const bridged={collection:name=>db.collection(name),runTransaction:cb=>cb(tx)};
    const created=await saveCatalogDraft({db:bridged,input:{...data,institutionId:inst,
      recordId:data.recordId,parentId:courseId,type:'lesson',expectedRevision:0},
      auth,serverTimestamp});
    if(created.revision!==1||created.status!=='draft')
      throw Error('lesson_import_unexpected_catalog_result');
    const cursor=old.cursor+1,next={...old,cursor,revision:old.revision+1,
      status:cursor===old.items.length?'completed':'running'};
    persist(next);return {batch:publicRow(next),createdLessonId:data.recordId};
    function persist(row){
      if(old)tx.set(ref,{...row,updatedAt:serverTimestamp()});
      else tx.create(ref,{...row,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
      tx.create(receipts.doc(`${id}_r${row.revision}`),{
        recordId:id,institutionId:inst,courseId,revision:row.revision,
        digest:proof(row),actorUid:auth.uid,at:serverTimestamp()});
    }
  });
}
module.exports={MAX,MAX_BYTES,validate,key,proof,check,publicRow,run};
