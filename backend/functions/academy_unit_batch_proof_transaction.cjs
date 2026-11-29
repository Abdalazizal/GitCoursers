'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const G=require('./academy_unit_availability_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const B=require('./academy_completion_batch_logic.cjs');
const M=require('./academy_unit_batch_proof_logic.cjs');
const Rate=require('./academy_unit_cohort_rate_logic.cjs');
const {record}=require('./academy_lesson_completion_transaction.cjs');
/** Student-requested scan of ALREADY independently approved lesson decisions.
 * Transactions are limited to 16 lessons; neither counters nor authorizations
 * from the client are trusted. Each page/approval gets an immutable receipt.
 */
async function runUnitBatchProof({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>1300)throw Error('invalid_unit_proof_request');
  const inst=L.identifier(input.institutionId,L.INST);
  const courseId=L.identifier(input.courseId),targetUnitId=L.identifier(input.unitId);
  const mode=input.mode??'previous';
  if(!['previous','ownUnit'].includes(mode))throw Error('invalid_unit_proof_mode');
  const cohortId=L.identifier(input.cohortId),action=input.action;
  if(!['status','start','advance','finish'].includes(action))throw Error('invalid_unit_proof_action');
  L.member(auth,inst,['student']);
  const root=db.collection('institutions').doc(inst),states=root.collection('academy_unit_proof_states');
  const receipts=root.collection('academy_unit_proof_audit');
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    // V6.39: a learner may also certify their final/current large unit for
    // the institutional denominator. A previous-unit unlock remains unchanged.
    const priorUnitId=mode==='ownUnit'?targetUnitId:
      G.previousUnitId({unitId:targetUnitId},anc.course);
    if(!priorUnitId||!anc.course.outline.some(u=>u.id===priorUnitId))
      throw Error('unit_does_not_require_previous');
    // Live course enrollment and independently approved program admission.
    const enrolled=await T.learner(tx,{root},auth,anc,cohortId);
    const enrollmentId=enrolled.proof.enrollmentRecordId;
    const stateId=M.id(courseId,priorUnitId,cohortId,enrollmentId,auth.uid);
    const ref=states.doc(stateId),snap=await tx.get(ref);
    const existing=snap.exists?M.check(snap.data(),stateId,inst,courseId,
      priorUnitId,auth.uid,cohortId,enrollmentId):null;
    if(existing){
      const receipt=await tx.get(receipts.doc(`${stateId}_r${existing.revision}`));
      if(!receipt.exists||receipt.data()?.recordId!==stateId||
        receipt.data()?.revision!==existing.revision||
        receipt.data()?.digest!==L.digest(existing))throw Error('unit_proof_audit_failed');
    }
    const catalogEpoch=await B.getEpoch(tx,root,courseId);
    const learnerKey=H.entryId('course',courseId,null,cohortId,enrollmentId,auth.uid);
    const learnerEpoch=await B.getEpoch(tx,root,courseId,learnerKey);
    const rateEpochKey=Rate.cohortEpochId(courseId,cohortId);
    const rateEpoch=action==='start'||action==='finish'?
      await B.getEpoch(tx,root,courseId,rateEpochKey):null;
    const tick=now().getTime();
    const current=existing&&existing.courseRevision===anc.course.revision&&
      existing.catalogEpoch===catalogEpoch&&existing.learnerEpoch===learnerEpoch;
    if(action==='status')return {proof:M.expose(existing,tick),current:!!current,
      scope:M.SCOPE};
    if(action!=='start'&&!existing)throw Error('unit_proof_start_required');
    if(action!=='start'&&(!current||tick>=existing.expiresAt))
      throw Error('unit_proof_stale_restart_required');
    if(action!=='start'&&input.expectedRevision!==existing.revision)
      throw Error('revision_conflict');
    if(action==='start'){
      if(input.expectedRevision!==(existing?.revision||0))throw Error('revision_conflict');
      if(existing&&current&&(existing.status==='approved'||
        tick<existing.expiresAt))throw Error('unit_proof_session_active');
      // A small predecessor stays on the existing immediate transaction path.
      const probe=await tx.get(root.collection('academy_catalog')
        .where('parentId','==',courseId).where('type','==','lesson')
        .where('unitId','==',priorUnitId).where('status','==','published')
        .orderBy('__name__').limit(26));
      if(probe.size<=25)throw Error('unit_proof_batch_not_required');
      const next={recordId:stateId,institutionId:inst,courseId,unitId:priorUnitId,
        studentUid:auth.uid,cohortId,enrollmentRecordId:enrollmentId,
        courseRevision:anc.course.revision,catalogEpoch,learnerEpoch,
        status:'scanning',revision:(existing?.revision||0)+1,processed:0,pages:0,
        cursor:null,digest:M.EMPTY,expiresAt:tick+24*3600*1000};
      save(next);
      if(existing?.status==='approved')B.writeEpoch(tx,root,courseId,rateEpochKey,rateEpoch);
      return {proof:M.expose(next,tick),current:true,scope:M.SCOPE};
    }
    if(action==='advance'){
      if(existing.status!=='scanning')throw Error('unit_proof_invalid_transition');
      let q=root.collection('academy_catalog').where('parentId','==',courseId)
        .where('type','==','lesson').where('unitId','==',priorUnitId)
        .where('status','==','published').orderBy('__name__');
      if(existing.cursor)q=q.startAfter(existing.cursor);
      const results=await tx.get(q.limit(M.PAGE+1));
      const page=results.docs.slice(0,M.PAGE);
      if(!page.length||existing.pages>=M.MAX_PAGES)throw Error('unit_proof_page_limit');
      let digest=existing.digest;
      for(const doc of page){
        const lesson=doc.data();
        if(!lesson||lesson.recordId!==doc.id||lesson.institutionId!==inst||
          lesson.parentId!==courseId||lesson.type!=='lesson'||lesson.unitId!==priorUnitId||
          lesson.status!=='published'||!Number.isSafeInteger(lesson.revision)||lesson.revision<1)
          throw Error('unit_proof_lesson_integrity_failed');
        const completionId=H.entryId('lesson',courseId,doc.id,cohortId,enrollmentId,auth.uid);
        const row=await record(tx,root.collection('academy_lesson_completions'),
          root.collection('academy_lesson_completion_audit'),completionId,inst,'lesson');
        if(!row||row.studentUid!==auth.uid||row.courseId!==courseId||
          row.lessonId!==doc.id||row.cohortId!==cohortId||
          row.enrollmentRecordId!==enrollmentId||row.status!=='approved'||
          row.lessonRevision!==lesson.revision||row.courseRevision!==anc.course.revision)
          throw Error('unit_proof_lessons_not_approved');
        digest=M.advance(digest,lesson);
      }
      const processed=existing.processed+page.length;
      if(processed>M.MAX_LESSONS)throw Error('unit_proof_lesson_limit');
      const complete=results.size<=M.PAGE;
      if(complete&&processed<=25)throw Error('unit_proof_count_mismatch');
      const next={...existing,revision:existing.revision+1,pages:existing.pages+1,
        processed,cursor:page.at(-1).id,digest,status:complete?'ready':'scanning'};
      save(next);return {proof:M.expose(next,tick),current:true,scope:M.SCOPE};
    }
    if(existing.status!=='ready')throw Error('unit_proof_not_ready');
    const next={...existing,status:'approved',revision:existing.revision+1};
    save(next);
    B.writeEpoch(tx,root,courseId,rateEpochKey,rateEpoch);
    return {proof:M.expose(next,tick),current:true,scope:M.SCOPE};
    function save(next){
      if(existing)tx.set(ref,{...next,updatedAt:serverTimestamp()});
      else tx.create(ref,{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
      tx.create(receipts.doc(`${stateId}_r${next.revision}`),{
        recordId:stateId,revision:next.revision,digest:L.digest(next),
        action,actorUid:auth.uid,at:serverTimestamp(),schemaVersion:1});
    }
  });
}
module.exports={runUnitBatchProof};
