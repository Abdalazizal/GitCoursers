'use strict';
const Logic=require('./academy_learning_hall_journal_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');

/** Transaction-scoped access: each request re-verifies current active enrollment,
 * published lesson ancestry, current gates and institutional prerequisites.
 * Injected `authorize` exists only for local unit tests; callable never supplies one.
 */
async function authorized(tx,ctx,auth,lessonId,cohortId){
  const anc=await T.ancestry(tx,ctx.root,ctx.root.id,lessonId);
  const {proof}=await T.learner(tx,ctx,auth,anc,cohortId);
  const permitted=await require('./academy_prerequisite_access.cjs').evaluateTarget(
    tx,ctx.root,anc.course,'lesson',lessonId,auth.uid,cohortId,proof);
  if(!permitted.allowed)throw Error('institutional_lesson_prerequisite_not_completed');
  const policy=await require('./academy_learning_hall_policy_transaction.cjs')
    .getEffective(tx,ctx.root,ctx.root.id,anc.course.recordId,lessonId);
  return {proof,sourceVersion:String(anc.lesson.updatedAt||''),policy};
}
async function runLearningHallJournal({db,auth,input,now=()=>new Date(),authorize=authorized}){
  const request=Logic.validateRequest(input);
  L.member(auth,request.institutionId,['student']);
  const ctx=T.context(db,request.institutionId);
  const id=Logic.recordId(auth.uid,request.cohortId,request.lessonId,
    request.mediaKind,request.sourceHash);
  const notes=ctx.root.collection('academy_learning_hall_private');
  const history=ctx.root.collection('academy_learning_hall_private_audit');
  return db.runTransaction(async tx=>{
    const {proof,sourceVersion,policy}=await authorize(tx,ctx,auth,request.lessonId,request.cohortId);
    if(!proof||typeof proof.enrollmentRecordId!=='string'||!sourceVersion||sourceVersion.length>120)
      throw Error('learning_hall_access_proof_invalid');
    const ref=notes.doc(id),snap=await tx.get(ref);
    const previous=Logic.validateRecord(snap.exists?snap.data():null,id,auth.uid,
      request.institutionId,request.cohortId,request.lessonId,
      request.mediaKind,request.sourceHash);
    if(previous){
      const auditSnap=await tx.get(history.doc(`${id}_r${previous.revision}`));
      const audited=auditSnap.exists?auditSnap.data():null;
      if(!audited||audited.revision!==previous.revision||audited.id!==id||
        audited.digest!==Logic.digest(previous)||audited.ownerUid!==auth.uid)
        throw Error('learning_hall_audit_integrity_failed');
      if(previous.enrollmentRecordId!==proof.enrollmentRecordId)
        throw Error('learning_hall_enrollment_changed');
    }
    if(request.action==='read')return Logic.view(previous,sourceVersion);
    if(request.action==='save'&&policy?.settings?.notesEnabled===false)
      throw Error('learning_hall_notes_disabled_by_policy');
    const revision=previous?.revision||0;
    if(revision!==request.expectedRevision)throw Error('revision_conflict');
    if(request.action==='remove'&&(!previous||previous.deleted))
      throw Error('learning_hall_record_missing');
    if(request.action==='save'&&previous&&!previous.deleted&&
      previous.sourceVersion!==sourceVersion&&request.acknowledgeSourceChange!==true)
      throw Error('learning_hall_source_review_required');
    const time=now();
    if(!(time instanceof Date)||!Number.isFinite(time.getTime()))throw Error('invalid_server_clock');
    const next={id,institutionId:request.institutionId,ownerUid:auth.uid,
      cohortId:request.cohortId,lessonId:request.lessonId,
      mediaKind:request.mediaKind,sourceHash:request.sourceHash,
      enrollmentRecordId:proof.enrollmentRecordId,
      scope:Logic.PUBLIC_SCOPE,schemaVersion:1,sourceVersion,revision:revision+1,
      deleted:request.action==='remove',
      positionMs:request.action==='save'?request.positionMs:0,
      durationMs:request.action==='save'?request.durationMs:0,
      page:request.action==='save'?request.page:0,
      note:request.action==='save'?request.note:'',
      anchors:request.action==='save'?request.anchors.map(x=>({at:x.at,label:x.label.trim()})):[],
      updatedAt:time.toISOString()};
    // All reads happen before either write, per Firestore transaction contract.
    if(previous)tx.set(ref,next);else tx.create(ref,next);
    tx.create(history.doc(`${id}_r${next.revision}`),{
      id,ownerUid:auth.uid,revision:next.revision,
      digest:Logic.digest(next),action:request.action,at:time.toISOString()});
    return Logic.view(next,sourceVersion);
  });
}
module.exports={authorized,runLearningHallJournal};
