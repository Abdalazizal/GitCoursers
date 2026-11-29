'use strict';
/** V6.39: exact counted cohort denominator after complete server-audited scan.
 * Never derive unique students from lesson/evidence event counts.
 * All three epochs are verified on EVERY page: enrollment, admission and completion.
 */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const PAGE=2,LARGE_PAGE=1,LESSON_PAGE=16,MAX_LESSONS=1200,MAX_STUDENTS=10000,
  MAX_PAGES=MAX_STUDENTS*(Math.ceil(MAX_LESSONS/LESSON_PAGE)+2);
const SCOPE='verified_active_admitted_unique_enrollments_internal_unit_completion';
const HEX=/^[a-f0-9]{64}$/;
function cohortEpochId(courseId,cohortId){
  L.identifier(courseId);L.identifier(cohortId);
  return 'unit_rate_'+createHash('sha256').update(`${courseId}\0${cohortId}`).digest('hex').slice(0,48);
}
function id(courseId,unitId,cohortId,actorUid){
  for(const part of [courseId,unitId,cohortId,actorUid])L.identifier(part);
  return 'ur_'+createHash('sha256').update([courseId,unitId,cohortId,actorUid].join('\0')).digest('hex').slice(0,48);
}
function integer(value,min=0,max=100000000){return Number.isSafeInteger(value)&&value>=min&&value<=max;}
function rate(completed,enrolled){
  if(!integer(enrolled,0,MAX_STUDENTS)||!integer(completed,0,enrolled))throw Error('unit_rate_integrity_failed');
  return enrolled===0?null:Math.round(completed*10000/enrolled)/100;
}
function validate(row,idValue,inst,courseId,unitId,cohortId,uid){
  if(!row||row.recordId!==idValue||row.institutionId!==inst||
    row.courseId!==courseId||row.unitId!==unitId||row.cohortId!==cohortId||row.actorUid!==uid||
    !['scanning','completed'].includes(row.status)||
    !integer(row.revision,1)||!integer(row.courseRevision,1)||
    !integer(row.catalogEpoch)||!integer(row.completionEpoch)||
    !integer(row.enrollmentEpoch)||!integer(row.admissionEpoch)||
    !integer(row.verifiedEnrolled,0,MAX_STUDENTS)||
    !integer(row.completedCount,0,row.verifiedEnrolled)||
    !integer(row.candidates,0,MAX_STUDENTS)||!integer(row.excludedUnadmitted,0,MAX_STUDENTS)||
    row.verifiedEnrolled+row.excludedUnadmitted!==row.candidates||
    !integer(row.pages,0,MAX_PAGES)||
    !integer(row.activeCount,0,MAX_STUDENTS)||
    !integer(row.cohortRevision,1)||!integer(row.termRevision,1)||
    !L.ID.test(row.termId||'')||
    ![PAGE,LARGE_PAGE].includes(row.pageSize)||
    typeof row.largeUnit!=='boolean'||
    (row.largeUnit&&row.pageSize!==LARGE_PAGE)||
    (!row.largeUnit&&row.pageSize!==PAGE)||
    !integer(row.pendingLessonsScanned,0,MAX_LESSONS)||
    (row.pendingUid!==null&&
      (!L.UID.test(row.pendingUid)||!HEX.test(row.pendingMemberId||'')||
       !L.ID.test(row.pendingEnrollmentRecordId||'')))||
    (row.pendingUid===null&&
      (row.pendingMemberId!==null||row.pendingEnrollmentRecordId!==null||
       row.pendingLessonCursor!==null||row.pendingLessonsScanned!==0))||
    (row.pendingLessonCursor!==null&&!L.ID.test(row.pendingLessonCursor))||
    (row.status==='completed'&&row.pendingUid!==null)||
    (row.cursor!==null&&!HEX.test(row.cursor))||
    !integer(row.expiresAt,1,Number.MAX_SAFE_INTEGER)||
    (row.completedAtUtc!==null&&
      (typeof row.completedAtUtc!=='string'||
        !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(row.completedAtUtc)))||
    (row.status==='completed'&&
      (row.pages===0||row.candidates!==row.activeCount||!row.completedAtUtc))||
    (row.status==='scanning'&&row.completedAtUtc!==null))throw Error('unit_rate_integrity_failed');
  return row;
}
function publicState(row,now,current=true){
  if(!row)return null;
  return {courseId:row.courseId,unitId:row.unitId,cohortId:row.cohortId,
    status:row.status,revision:row.revision,candidates:row.candidates,
    verifiedEnrolled:row.verifiedEnrolled,completedCount:row.completedCount,
    incompleteCount:row.verifiedEnrolled-row.completedCount,
    excludedUnadmitted:row.excludedUnadmitted,pages:row.pages,pageSize:row.pageSize,
    verifyingOneStudent:row.pendingUid!==null,
    verifiedLessonCountInCurrentStudent:row.pendingLessonsScanned,
    // An interim percentage is misleading; publish only when fully scanned.
    completionRatePercent:row.status==='completed'&&current?rate(row.completedCount,row.verifiedEnrolled):null,
    complete:row.status==='completed'&&current,expired:now>=row.expiresAt,
    completedAtUtc:row.status==='completed'&&current?row.completedAtUtc:null,
    scope:SCOPE,officialGrades:false};
}
module.exports={PAGE,LARGE_PAGE,LESSON_PAGE,MAX_LESSONS,MAX_STUDENTS,MAX_PAGES,SCOPE,cohortEpochId,id,integer,rate,validate,publicState};
