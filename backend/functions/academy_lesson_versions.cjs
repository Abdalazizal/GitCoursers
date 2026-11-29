'use strict';
/** Immutable full curricular content snapshots across every catalog authoring
 * route. A restore is never a direct overwrite: it re-enters draft governance.
 * Legacy data are backfilled on first governed update; pre-existing revisions
 * with no capture cannot be recreated or claimed to be restorable.
 */
const crypto=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const FIELDS=['institutionId','recordId','parentId','type','title','description',
  'metadata','unitId','sequence','durationSeconds','prerequisites','contentBlocks',
  'status','revision','lastEditorUid','lastReviewerUid'];
const hex=s=>typeof s==='string'&&/^[a-f0-9]{64}$/.test(s);
function key(lessonId,revision){
  if(!ID.test(lessonId||'')||!Number.isSafeInteger(revision)||revision<1||revision>99999999)
    throw Error('invalid_lesson_version');
  return crypto.createHash('sha256').update(`lesson-version|${lessonId}|${revision}`)
    .digest('hex');
}
function content(row){
  if(!row||row.type!=='lesson'||!ID.test(row.recordId||'')||
     !Number.isSafeInteger(row.revision)||row.revision<1)
    throw Error('lesson_version_source_invalid');
  const payload={};
  for(const name of FIELDS){if(row[name]!==undefined)payload[name]=row[name];}
  return payload;
}
function digest(value){return crypto.createHash('sha256').update(JSON.stringify(value)).digest('hex');}
function snapshot(row,action,actorUid){
  if(!['legacy_baseline','edit','submit','approve','reject'].includes(action)||
    !ID.test(actorUid||''))throw Error('invalid_lesson_version_action');
  const body=content(row),id=key(body.recordId,body.revision);
  const result={recordId:id,institutionId:body.institutionId,
    courseId:body.parentId,lessonId:body.recordId,revision:body.revision,
    action,actorUid,body,bodyDigest:digest(body)};
  return {...result,receiptDigest:digest(result)};
}
function check(row,id,inst,courseId,lessonId,revision){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.courseId!==courseId||
    row.lessonId!==lessonId||row.revision!==revision||row.body?.type!=='lesson'||
    row.body?.recordId!==lessonId||row.body?.institutionId!==inst||
    row.body?.parentId!==courseId||row.body?.revision!==revision||
    !hex(row.bodyDigest)||row.bodyDigest!==digest(row.body)||
    !hex(row.receiptDigest)||row.receiptDigest!==digest({recordId:row.recordId,
      institutionId:row.institutionId,courseId:row.courseId,lessonId:row.lessonId,
      revision:row.revision,action:row.action,actorUid:row.actorUid,
      body:row.body,bodyDigest:row.bodyDigest}))throw Error('lesson_version_integrity_failed');
  return row;
}
/** Only reads here: caller invokes returned writes after all transaction reads. */
async function plan(tx,root,previous,next,actorUid,action){
  if(next?.type!=='lesson')return ()=>{};
  const collection=root.collection('academy_lesson_versions');
  const values=[];
  if(previous?.type==='lesson'){
    const priorRef=collection.doc(key(previous.recordId,previous.revision));
    const snap=await tx.get(priorRef);
    if(snap.exists)check(snap.data(),key(previous.recordId,previous.revision),next.institutionId,previous.parentId,
      previous.recordId,previous.revision);
    else values.push({ref:priorRef,data:snapshot(previous,'legacy_baseline',actorUid)});
  }
  const nextRef=collection.doc(key(next.recordId,next.revision));
  const existing=await tx.get(nextRef);
  if(existing.exists)throw Error('lesson_version_revision_already_captured');
  values.push({ref:nextRef,data:snapshot(next,action,actorUid)});
  return ()=>{for(const item of values)tx.create(item.ref,item.data);};
}
function changes(before,after){
  const names=['title','description','metadata','unitId','sequence',
    'durationSeconds','prerequisites','contentBlocks','status'];
  return names.filter(name=>JSON.stringify(before?.[name]??null)!==
    JSON.stringify(after?.[name]??null));
}
module.exports={key,content,digest,snapshot,check,plan,changes};
