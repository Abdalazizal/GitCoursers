'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const B=require('./academy_completion_batch_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const {record,employeeProof}=require('./academy_lesson_completion_transaction.cjs');
const Inbox=require('./academy_learning_inbox_logic.cjs');
/** Multi-transaction snapshot protocol; each page is atomic and audit-receipted.
 * The catalog and learner change counters are rechecked on every page and final commit.
 * This protocol protects against ordinary catalog/completion writes through deployed callables;
 * privileged out-of-band Admin SDK writes must follow the same epoch discipline.
 */
async function runCompletionBatch({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId);
  const cohortId=L.identifier(input.cohortId),studentUid=L.identifier(input.studentUid,L.UID);
  const action=input.action,uid=L.identifier(auth?.uid,L.UID);
  L.member(auth,inst,['admin']);
  if(!['batchStatus','startCourseBatch','advanceCourseBatch','finishCourseBatch']
    .includes(action))throw new Error('invalid_completion_batch_action');
  const root=db.collection('institutions').doc(inst);
  const docs=root.collection('academy_course_completion_batch_states');
  const events=root.collection('academy_course_completion_batch_audit');
  const courseCompletions=root.collection('academy_course_completions');
  const courseAudit=root.collection('academy_course_completion_audit');
  const lessonCompletions=root.collection('academy_lesson_completions');
  const lessonAudit=root.collection('academy_lesson_completion_audit');
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    const proof=await employeeProof(tx,root,auth,anc,cohortId,studentUid,'approve');
    const id=H.entryId('course',courseId,null,cohortId,
      proof.enrollmentRecordId,studentUid);
    const snapshot=await tx.get(docs.doc(id));
    const prior=snapshot.exists?B.checkBatch(snapshot.data(),id,inst,courseId,
      cohortId,studentUid,proof.enrollmentRecordId):null;
    if(prior){
      const receipt=await tx.get(events.doc(`${id}_r${prior.revision}`));
      if(!receipt.exists||receipt.data()?.recordId!==id||
        receipt.data()?.revision!==prior.revision||
        receipt.data()?.digest!==L.digest(prior))
        throw new Error('completion_batch_audit_failed');
    }
    if(action==='batchStatus')return {batch:B.publicBatch(prior,uid,now().getTime()),scope:B.SCOPE};
    if(prior&&prior.ownerUid!==uid &&
      !(action==='startCourseBatch'&&now().getTime()>=prior.expiresAt))
      throw new Error('completion_batch_owned_by_another_admin');
    L.revision(input.expectedRevision,prior?.revision||0);
    const catalogEpoch=await B.getEpoch(tx,root,courseId);
    const learnerEpoch=await B.getEpoch(tx,root,courseId,id);
    const day=H.stampDay(now);
    if(action==='startCourseBatch'){
      // A cheap bounded probe prevents a batch from bypassing direct verification
      // for small courses; query ordering is exactly the order used by paging.
      const check=await tx.get(root.collection('academy_catalog')
        .where('parentId','==',courseId).where('type','==','lesson')
        .where('status','==','published').orderBy('__name__').limit(101));
      if(check.size<=100)throw new Error('completion_batch_not_required');
      const expire=new Date(now().getTime()+24*3600*1000).toISOString().slice(0,10);
      // Use time-of-day epoch milliseconds, not just the date, for strict expiry.
      const expiresAt=now().getTime()+24*3600*1000;
      const next={recordId:id,institutionId:inst,courseId,cohortId,studentUid,
        enrollmentRecordId:proof.enrollmentRecordId,ownerUid:uid,
        courseRevision:anc.course.revision,catalogEpoch,studentEpoch:learnerEpoch,
        status:'scanning',revision:(prior?.revision||0)+1,processed:0,pages:0,
        cursor:null,digest:B.EMPTY_DIGEST,expiresOn:expire,expiresAt};
      await save(next);return {batch:B.publicBatch(next,uid,now().getTime()),scope:B.SCOPE};
    }
    if(!prior)throw new Error('completion_batch_start_required');
    if(!Number.isFinite(prior.expiresAt)||now().getTime()>=prior.expiresAt)
      throw new Error('completion_batch_expired');
    if(prior.courseRevision!==anc.course.revision||
      prior.catalogEpoch!==catalogEpoch||prior.studentEpoch!==learnerEpoch)
      throw new Error('completion_snapshot_stale_restart_required');
    if(action==='advanceCourseBatch'){
      if(prior.status!=='scanning')throw new Error('invalid_completion_batch_transition');
      let query=root.collection('academy_catalog').where('parentId','==',courseId)
        .where('type','==','lesson').where('status','==','published')
        .orderBy('__name__');
      if(prior.cursor)query=query.startAfter(prior.cursor);
      const scan=await tx.get(query.limit(B.PAGE+1));
      const page=scan.docs.slice(0,B.PAGE);
      if(!page.length)throw new Error('completion_batch_empty_page');
      let digest=prior.digest;
      for(const doc of page){
        const lesson=doc.data();
        if(!lesson||lesson.recordId!==doc.id||lesson.type!=='lesson'||
          lesson.parentId!==courseId||lesson.institutionId!==inst||
          lesson.status!=='published'||!Number.isSafeInteger(lesson.revision)||
          lesson.revision<1||!anc.course.outline.some(u=>u.id===lesson.unitId))
          throw new Error('completion_lesson_integrity_failed');
        const itemId=H.entryId('lesson',courseId,lesson.recordId,cohortId,
          proof.enrollmentRecordId,studentUid);
        const completion=await record(tx,lessonCompletions,lessonAudit,itemId,inst,'lesson');
        if(!completion||completion.studentUid!==studentUid||
          completion.enrollmentRecordId!==proof.enrollmentRecordId||
          completion.cohortId!==cohortId||completion.courseId!==courseId||
          completion.lessonId!==doc.id||completion.status!=='approved'||
          completion.lessonRevision!==lesson.revision||
          completion.courseRevision!==anc.course.revision)
          throw new Error('completion_lessons_not_approved');
        digest=B.advanceDigest(digest,lesson);
      }
      const processed=prior.processed+page.length;
      if(processed>B.MAX_BATCH_LESSONS)throw new Error('completion_batch_lesson_limit');
      const ready=scan.size<=B.PAGE;
      if(ready&&processed<=100)throw new Error('completion_batch_count_mismatch');
      const next={...prior,revision:prior.revision+1,pages:prior.pages+1,
        processed,cursor:page.at(-1).id,digest,status:ready?'ready':'scanning'};
      await save(next);return {batch:B.publicBatch(next,uid,now().getTime()),scope:B.SCOPE};
    }
    if(prior.status!=='ready')throw new Error('completion_batch_not_ready');
    const previous=await record(tx,courseCompletions,courseAudit,id,inst,'course');
    L.revision(input.expectedCourseRevision,previous?.revision||0);
    if(previous?.status==='approved'&&previous.courseRevision===anc.course.revision&&
      previous.lessonSetDigest===prior.digest&&
      previous.catalogEpoch===catalogEpoch&&previous.studentEpoch===learnerEpoch)
      throw new Error('invalid_completion_transition');
    const nextCourse={recordId:id,kind:'course',institutionId:inst,
      courseId,studentUid,cohortId,enrollmentRecordId:proof.enrollmentRecordId,
      courseRevision:anc.course.revision,lessonSetDigest:prior.digest,
      catalogEpoch,studentEpoch:learnerEpoch,batchVersion:1,
      lessonCount:prior.processed,status:'approved',revision:(previous?.revision||0)+1,
      requestedOn:previous?.requestedOn||day,studentNote:'',verifierUid:null,
      verifierNote:null,approverUid:uid,reviewReason:'',completedOn:day};
    const saved={...prior,revision:prior.revision+1,status:'completed'};
    await require('./academy_prerequisite_evidence_epoch.cjs').bump(
      tx,root,cohortId,serverTimestamp);
    await save(saved);
    if(previous)tx.set(courseCompletions.doc(id),{...nextCourse,updatedAt:serverTimestamp()});
    else tx.create(courseCompletions.doc(id),{...nextCourse,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    tx.create(courseAudit.doc(`${id}_r${nextCourse.revision}`),{
      recordId:id,revision:nextCourse.revision,digest:L.digest(nextCourse),
      action:'approveCourseBatch',actorUid:uid,at:serverTimestamp(),schemaVersion:1});
    Inbox.append(tx,root,nextCourse,'approveCourse',studentUid,uid,serverTimestamp,day);
    return {batch:B.publicBatch(saved,uid,now().getTime()),record:H.publicRecord(nextCourse),scope:B.SCOPE};
    async function save(next){
      if(prior)tx.set(docs.doc(id),{...next,updatedAt:serverTimestamp()});
      else tx.create(docs.doc(id),{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
      tx.create(events.doc(`${id}_r${next.revision}`),{
        recordId:id,revision:next.revision,digest:L.digest(next),
        action,actorUid:uid,at:serverTimestamp(),schemaVersion:1});
    }
  });
}
module.exports={runCompletionBatch};
