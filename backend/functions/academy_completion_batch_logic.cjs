'use strict';
/** Snapshot guards for batched, independently verified INTERNAL completion.
 * No official marks, certificates or student activity scores are written here.
 * All catalog mutations MUST advance the catalog epoch in the same transaction.
 * All lesson completion mutations MUST advance the learner epoch likewise.
 */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const PAGE=20;
const MAX_BATCH_LESSONS=300; // Catalog editing already caps siblings at 300.
const SCOPE='internal_verified_course_completion_not_official_grade_or_certificate';
const EMPTY_DIGEST='0'.repeat(64);
const hex=value=>typeof value==='string'&&/^[0-9a-f]{64}$/.test(value);
function epochRef(root,courseId,learnerKey){
  return root.collection(learnerKey?'academy_completion_student_epochs':
    'academy_course_catalog_epochs').doc(learnerKey||courseId);
}
async function getEpoch(tx,root,courseId,learnerKey){
  L.identifier(courseId);
  const id=learnerKey||courseId;
  const snap=await tx.get(epochRef(root,courseId,learnerKey));
  if(!snap.exists)return 0;
  const row=snap.data();
  if(!row||row.schemaVersion!==1||row.institutionId!==root.id||
    row.courseId!==courseId||row.recordId!==id||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>100000000)
    throw new Error('completion_epoch_integrity_failed');
  return row.revision;
}
function writeEpoch(tx,root,courseId,learnerKey,revision){
  if(!Number.isSafeInteger(revision)||revision<0||revision>=100000000)
    throw new Error('completion_epoch_overflow');
  const id=learnerKey||courseId;
  tx.set(epochRef(root,courseId,learnerKey),{schemaVersion:1,institutionId:root.id,
    courseId,recordId:id,revision:revision+1});
}
function advanceDigest(digest,lesson){
  if(!hex(digest)||!lesson||!L.ID.test(lesson.recordId)||
    !Number.isSafeInteger(lesson.revision)||lesson.revision<1)
    throw new Error('completion_batch_digest_invalid');
  return createHash('sha256').update(`${digest}\0${lesson.recordId}\0${lesson.revision}`)
    .digest('hex');
}
function checkBatch(row,id,inst,courseId,cohortId,studentUid,enrollmentRecordId){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.courseId!==courseId||
    row.cohortId!==cohortId||row.studentUid!==studentUid||
    row.enrollmentRecordId!==enrollmentRecordId||!L.UID.test(row.ownerUid||'')||
    !['scanning','ready','completed'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.catalogEpoch)||row.catalogEpoch<0||
    !Number.isSafeInteger(row.studentEpoch)||row.studentEpoch<0||
    !Number.isSafeInteger(row.courseRevision)||row.courseRevision<1||
    !Number.isSafeInteger(row.processed)||row.processed<0||row.processed>MAX_BATCH_LESSONS||
    !Number.isSafeInteger(row.pages)||row.pages<0||row.pages>20||
    !hex(row.digest)||
    (row.cursor!==null&&!L.ID.test(row.cursor))||
    !Number.isSafeInteger(row.expiresAt)||row.expiresAt<=0||
    typeof row.expiresOn!=='string'||!/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(row.expiresOn)||
    (row.status==='ready'&&row.processed<=100)||
    (row.status==='completed'&&row.processed<=100))
    throw new Error('completion_batch_integrity_failed');
  return row;
}
function publicBatch(row,viewerUid,nowMs){return row?{status:row.status,revision:row.revision,
  processed:row.processed,pages:row.pages,courseRevision:row.courseRevision,
  expiresOn:row.expiresOn,scope:SCOPE,
  manageable:viewerUid===row.ownerUid,expired:nowMs>=row.expiresAt}:null;}
module.exports={PAGE,MAX_BATCH_LESSONS,SCOPE,EMPTY_DIGEST,epochRef,getEpoch,
  writeEpoch,advanceDigest,checkBatch,publicBatch};
