'use strict';
/** Strict, server-only previous-unit completion proof. No client-provided counters.
 * A unit unlock is NOT a certificate or independent official learning result.
 * Large prior units fail CLOSED until an audited paged snapshot protocol is added.
 */
const G=require('./academy_unit_availability_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const MAX_PRIOR_LESSONS=25;
const Batch=require('./academy_completion_batch_logic.cjs');
const P=require('./academy_unit_batch_proof_logic.cjs');
async function hasCompletedUnit(tx,root,course,completedUnitId,uid,cohortId,proof){
  L.identifier(completedUnitId);L.identifier(uid);L.identifier(cohortId);
  L.identifier(proof?.enrollmentRecordId);
  if(!Array.isArray(course.outline)||!course.outline.some(u=>u.id===completedUnitId))
    throw Error('unit_not_found');
  const page=await tx.get(root.collection('academy_catalog')
    .where('parentId','==',course.recordId).where('type','==','lesson')
    .where('unitId','==',completedUnitId).where('status','==','published')
    .limit(MAX_PRIOR_LESSONS+1));
  if(page.size>MAX_PRIOR_LESSONS){
    // Verify server-audited, paged evidence bound to the active enrollment.
    // Epoch changes invalidate ALL earlier snapshots, including after revocation.
    const id=P.id(course.recordId,completedUnitId,cohortId,proof.enrollmentRecordId,uid);
    const snap=await tx.get(root.collection('academy_unit_proof_states').doc(id));
    if(!snap.exists)return false;
    const row=P.check(snap.data(),id,root.id,course.recordId,completedUnitId,uid,cohortId,
      proof.enrollmentRecordId);
    if(row.status!=='approved'||
      row.courseRevision!==course.revision)return false;
    const receipt=await tx.get(root.collection('academy_unit_proof_audit')
      .doc(`${id}_r${row.revision}`));
    if(!receipt.exists||receipt.data()?.recordId!==id||
      receipt.data()?.revision!==row.revision||receipt.data()?.digest!==L.digest(row))
      throw Error('unit_proof_audit_failed');
    const catalogEpoch=await Batch.getEpoch(tx,root,course.recordId);
    const learnerKey=H.entryId('course',course.recordId,null,cohortId,
      proof.enrollmentRecordId,uid);
    const learnerEpoch=await Batch.getEpoch(tx,root,course.recordId,learnerKey);
    return row.catalogEpoch===catalogEpoch&&row.learnerEpoch===learnerEpoch;
  }
  if(page.size===0)return false; // empty units never count as completion proof
  for(const doc of page.docs){
    const lesson=doc.data();
    if(lesson.recordId!==doc.id||lesson.institutionId!==root.id||
      lesson.parentId!==course.recordId||lesson.unitId!==completedUnitId||
      lesson.status!=='published'||!Number.isSafeInteger(lesson.revision)||lesson.revision<1)
      throw Error('unit_prerequisite_lesson_integrity_failed');
    const id=H.entryId('lesson',course.recordId,doc.id,cohortId,
      proof.enrollmentRecordId,uid);
    const recordSnap=await tx.get(root.collection('academy_lesson_completions').doc(id));
    if(!recordSnap.exists)return false;
    const row=H.checkRecord(recordSnap.data(),id,root.id,'lesson');
    const receipt=await tx.get(root.collection('academy_lesson_completion_audit')
      .doc(`${id}_r${row.revision}`));
    if(!receipt.exists||receipt.data()?.recordId!==id||
      receipt.data()?.revision!==row.revision||receipt.data()?.digest!==L.digest(row))
      throw Error('unit_prerequisite_audit_failed');
    if(row.status!=='approved'||row.studentUid!==uid||row.cohortId!==cohortId||
      row.enrollmentRecordId!==proof.enrollmentRecordId||
      row.courseId!==course.recordId||row.lessonId!==doc.id||
      row.lessonRevision!==lesson.revision||row.courseRevision!==course.revision)
      return false;
  }
  return true;
}
async function unitIsUnlocked(tx,root,course,unitId,uid,cohortId,proof){
  const gate=G.effectiveGate({unitId},course);
  if(gate?.requiresPrevious){
    const previous=G.previousUnitId({unitId},course);
    if(!previous||!await hasCompletedUnit(tx,root,course,previous,uid,cohortId,proof))return false;
  }
  // Independent institution-wide policy is checked in the same verified transaction.
  const result=await require('./academy_prerequisite_access.cjs').evaluateTarget(
    tx,root,course,'unit',unitId,uid,cohortId,proof);
  return result.allowed;
}
async function assertLessonUnlocked(tx,root,course,lesson,uid,cohortId,proof){
  if(!await unitIsUnlocked(tx,root,course,lesson.unitId,uid,cohortId,proof))
    throw Error('unit_prerequisite_not_completed');
  await require('./academy_prerequisite_access.cjs').assertLesson(
    tx,root,course,lesson,uid,cohortId,proof);
}
module.exports={MAX_PRIOR_LESSONS,hasCompletedUnit,unitIsUnlocked,assertLessonUnlocked};
