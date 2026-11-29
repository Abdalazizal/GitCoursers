'use strict';
/** Audited, restartable lesson-catalog scan. A verified completion is
 * source-epoch-bound, never an estimate from one limited query. Reports can
 * exceed the former 300-document cap without a huge Firestore transaction. */
const crypto=require('node:crypto');
const S=require('./academy_lesson_studio_logic.cjs');
const U=require('./academy_units_logic.cjs');
const Batch=require('./academy_completion_batch_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const Dept=require('./academy_department_enterprise_logic.cjs');
const Access=require('./academy_department_enterprise_transaction.cjs');
const PAGE=25,MAX_RECORDS=50000,MAX_PAGES=2500,TTL_MS=24*3600*1000;
const EMPTY='0'.repeat(64);
function id(inst,course,uid){return crypto.createHash('sha256')
  .update(`${U.identifier(inst,U.INST)}|${U.identifier(course)}|${U.identifier(uid)}`)
  .digest('hex');}
function hash(value){return crypto.createHash('sha256').update(JSON.stringify(value)).digest('hex');}
function proof(row){const {createdAt,updatedAt,...safe}=row;return hash(safe);}
function check(row,inst,course,uid,docId){
  if(!row||row.recordId!==docId||row.institutionId!==inst||row.courseId!==course||
    row.ownerUid!==uid||!['scanning','ready'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.courseRevision)||row.courseRevision<1||
    !Number.isSafeInteger(row.catalogEpoch)||row.catalogEpoch<0||
    !Number.isSafeInteger(row.expiresAt)||row.expiresAt<=0||
    !Number.isSafeInteger(row.pages)||row.pages<0||row.pages>MAX_PAGES||
    !Number.isSafeInteger(row.inspectedRecords)||row.inspectedRecords<0||
    row.inspectedRecords>MAX_RECORDS||
    !Number.isSafeInteger(row.summary?.loadedLessons)||row.summary.loadedLessons<0||
    row.summary.loadedLessons>row.inspectedRecords||
    !Array.isArray(row.summary?.byUnit)||row.summary.byUnit.length>101||
    (row.cursor!==null&&!U.ID.test(row.cursor))||
    typeof row.digest!=='string'||!/^[a-f0-9]{64}$/.test(row.digest)||
    row.status==='ready'&&row.cursor===null)throw Error('lesson_scan_integrity_failed');
  return row;
}
function add(summary,lesson){
  const current=S.overview(lesson),unit=lesson.unitId||'__unassigned__';
  summary.loadedLessons++;
  summary[lesson.status]++;
  summary.plannedSeconds+=current.durationSeconds;
  summary.contentBlocks+=current.blocksCount;
  summary.textBlocks+=current.textCount;
  summary.externalBlocks+=current.externalCount;
  summary.prerequisiteLinks+=current.prerequisitesCount;
  if(!lesson.unitId)summary.unassigned++;
  const group=summary.byUnit.find(g=>g.unitId===unit);
  if(!group)throw Error('lesson_scan_unknown_unit');
  group.lessons++;group.plannedSeconds+=current.durationSeconds;
  if(lesson.status==='published')group.published++;
}
function empty(course){
  return {loadedLessons:0,drafts:0,submitted:0,published:0,plannedSeconds:0,
    contentBlocks:0,textBlocks:0,externalBlocks:0,unassigned:0,prerequisiteLinks:0,
    byUnit:[...course.outline.map(u=>({unitId:u.id,title:u.title,lessons:0,published:0,plannedSeconds:0})),
      {unitId:'__unassigned__',title:'دروس غير موزعة',lessons:0,published:0,plannedSeconds:0}]};
}
async function authorized(tx,root,auth,courseId){
  const anc=await C.courseAncestry(tx,root,root.id,courseId);
  if(auth.token.role==='teacher'){
    if(anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
  }else{
    const ref=root.collection('academy_department_access').doc(
      Access.accessKey(anc.department.recordId,auth.uid));
    const snap=await tx.get(ref);
    Dept.assertAccess(auth,snap.exists?snap.data():null,
      anc.department.recordId,'view');
  }
  return anc.course;
}
async function action({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  const {inst,courseId}=S.actor(input,auth),root=db.collection('institutions').doc(inst),
    scans=root.collection('academy_lesson_portfolio_scans'),
    audits=root.collection('academy_lesson_portfolio_scan_audit');
  const op=input.operation;
  if(!['start','advance','status','exportPage'].includes(op))
    throw Error('invalid_lesson_scan_operation');
  const docId=id(inst,courseId,auth.uid);
  return db.runTransaction(async tx=>{
    const course=await authorized(tx,root,auth,courseId);
    const ref=scans.doc(docId),snap=await tx.get(ref),old=snap.exists?
      check(snap.data(),inst,courseId,auth.uid,docId):null;
    if(old){
      const receipt=await tx.get(audits.doc(`${docId}_r${old.revision}`));
      if(!receipt.exists||receipt.data()?.recordId!==docId||
        receipt.data()?.revision!==old.revision||
        receipt.data()?.digest!==proof(old))throw Error('lesson_scan_receipt_invalid');
    }
    const epoch=await Batch.getEpoch(tx,root,courseId),time=now().getTime();
    if(op==='start'){
      if(input.expectedRevision!==(old?.revision||0)&&
        !(input.restart===true&&old&&(old.expiresAt<=time||
          old.catalogEpoch!==epoch||old.courseRevision!==course.revision)))
        throw Error('revision_conflict');
      const row={recordId:docId,institutionId:inst,courseId,ownerUid:auth.uid,
        status:'scanning',revision:(old?.revision||0)+1,
        catalogEpoch:epoch,courseRevision:course.revision,
        expiresAt:time+TTL_MS,inspectedRecords:0,pages:0,cursor:null,
        digest:EMPTY,summary:empty(course)};
      save(row);return {scan:publicRow(row),scope:'source_epoch_bound_restartable_lesson_scan'};
    }
    if(!old)throw Error('lesson_scan_start_required');
    if(old.expiresAt<=time)throw Error('lesson_scan_expired_restart_required');
    if(old.catalogEpoch!==epoch||old.courseRevision!==course.revision)
      throw Error('lesson_scan_stale_restart_required');
    if(op==='status')return {scan:publicRow(old),scope:'source_epoch_bound_lesson_scan'};
    if(op==='advance'){
      if(input.expectedRevision!==old.revision)throw Error('revision_conflict');
      if(old.status!=='scanning')throw Error('lesson_scan_already_complete');
      let q=root.collection('academy_catalog').where('parentId','==',courseId).orderBy('__name__');
      if(old.cursor)q=q.startAfter(old.cursor);
      const page=await tx.get(q.limit(PAGE+1));
      const selected=page.docs.slice(0,PAGE);
      if(!selected.length)throw Error('lesson_scan_empty_page');
      if(old.inspectedRecords+selected.length>MAX_RECORDS||old.pages>=MAX_PAGES)
        throw Error('lesson_scan_capacity_limit');
      const summary=structuredClone(old.summary);
      let digest=old.digest;
      for(const doc of selected){const record=doc.data();
        if(record.recordId!==doc.id||record.institutionId!==inst||
          record.parentId!==courseId)throw Error('lesson_scan_record_integrity_failed');
        if(record.type!=='lesson')continue;
        const item=S.check(record,doc.id,inst,courseId,course);
        add(summary,item);
        digest=Batch.advanceDigest(digest,item);
      }
      const finished=page.size<=PAGE;
      const row={...old,revision:old.revision+1,
        status:finished?'ready':'scanning',pages:old.pages+1,
        inspectedRecords:old.inspectedRecords+selected.length,
        cursor:selected.at(-1).id,digest,summary};
      save(row);return {scan:publicRow(row),scope:'source_epoch_bound_lesson_scan',
        note:finished?'final_all_pages_verified':'partial_do_not_present_as_total'};
    }
    if(old.status!=='ready')throw Error('lesson_scan_not_complete');
    // A completed scan attests to counts; CSV exports always re-read the same
    // source version in bounded 25-record pages, with no partial-total claim.
    const cursor=input.cursor==null?null:U.identifier(input.cursor);
    let q=root.collection('academy_catalog').where('parentId','==',courseId).orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const page=await tx.get(q.limit(PAGE+1)),selected=page.docs.slice(0,PAGE);
    const rows=[];
    for(const doc of selected){const row=doc.data();
      if(row.recordId!==doc.id||row.institutionId!==inst||row.parentId!==courseId)
        throw Error('lesson_scan_record_integrity_failed');
      if(row.type==='lesson')rows.push(S.check(row,doc.id,inst,courseId,course));
    }
    return {csv:S.csv(rows),rows:rows.length,hasMore:page.size>PAGE,
      nextCursor:page.size>PAGE?selected.at(-1).id:null,
      scanRevision:old.revision,scope:'complete_epoch_verified_lesson_portfolio_csv_page'};
    function save(row){
      if(old)tx.set(ref,{...row,updatedAt:serverTimestamp()});
      else tx.create(ref,{...row,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
      tx.create(audits.doc(`${docId}_r${row.revision}`),{recordId:docId,
        institutionId:inst,courseId,revision:row.revision,
        digest:proof(row),actorUid:auth.uid,at:serverTimestamp()});
    }
  });
}
function publicRow(row){return {status:row.status,revision:row.revision,
  pages:row.pages,inspectedRecords:row.inspectedRecords,
  summary:row.status==='ready'?row.summary:null,
  processedLessonCount:row.summary.loadedLessons,
  expiresAt:row.expiresAt,complete:row.status==='ready',
  scope:'course_catalog_verified_full_scan_not_official_student_results'};}
module.exports={PAGE,MAX_RECORDS,MAX_PAGES,TTL_MS,id,proof,check,add,empty,action,publicRow};
