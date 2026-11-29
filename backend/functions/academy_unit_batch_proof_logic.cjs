'use strict';
/** V6.38: server-certified, enrollment-bound proof of a large previous unit.
 * This is an access prerequisite, never an official completion/certificate.
 * Catalog and learner epochs invalidate a snapshot when content or approvals change.
 */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const PAGE=16,MAX_LESSONS=1200,MAX_PAGES=Math.ceil(MAX_LESSONS/PAGE);
const EMPTY='0'.repeat(64);
const SCOPE='enrollment_bound_previous_unit_unlock_not_official_result';
const HEX=/^[a-f0-9]{64}$/;
function id(courseId,priorUnitId,cohortId,enrollmentId,uid){
  for(const part of [courseId,priorUnitId,cohortId,enrollmentId,uid])L.identifier(part);
  return `up_${createHash('sha256').update([courseId,priorUnitId,cohortId,enrollmentId,uid].join('\0')).digest('hex').slice(0,48)}`;
}
function advance(digest,lesson){
  if(!HEX.test(digest)||!L.ID.test(lesson?.recordId||'')||
    !Number.isSafeInteger(lesson?.revision)||lesson.revision<1)
    throw Error('unit_proof_digest_invalid');
  return createHash('sha256').update(`${digest}\0${lesson.recordId}\0${lesson.revision}`).digest('hex');
}
function check(row,expected,inst,courseId,unitId,uid,cohortId,enrollmentId){
  if(!row||row.recordId!==expected||row.institutionId!==inst||
    row.courseId!==courseId||row.unitId!==unitId||row.studentUid!==uid||
    row.cohortId!==cohortId||row.enrollmentRecordId!==enrollmentId||
    !['scanning','ready','approved'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.courseRevision)||row.courseRevision<1||
    !Number.isSafeInteger(row.catalogEpoch)||row.catalogEpoch<0||
    !Number.isSafeInteger(row.learnerEpoch)||row.learnerEpoch<0||
    !Number.isSafeInteger(row.processed)||row.processed<0||row.processed>MAX_LESSONS||
    !Number.isSafeInteger(row.pages)||row.pages<0||row.pages>MAX_PAGES||
    (row.cursor!==null&&!L.ID.test(row.cursor))||!HEX.test(row.digest)||
    !Number.isSafeInteger(row.expiresAt)||row.expiresAt<=0||
    ((row.status==='ready'||row.status==='approved')&&row.processed<=25))
    throw Error('unit_proof_integrity_failed');
  return row;
}
function expose(row,now){return row?{status:row.status,revision:row.revision,
  processed:row.processed,pages:row.pages,expiresAt:row.expiresAt,
  stale:row.status!=='approved'&&now>=row.expiresAt,scope:SCOPE}:null;}
module.exports={PAGE,MAX_LESSONS,MAX_PAGES,EMPTY,SCOPE,id,advance,check,expose};
