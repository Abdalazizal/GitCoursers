
'use strict';
/** Verified internal completion attestations. NOT an official result or certificate. */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const SCOPE='internal_verified_course_completion_not_official_grade_or_certificate';
// A bounded atomic verification: 100 lessons require at most 200 completion/audit reads.
// Larger courses fail closed pending a durable multi-transaction snapshot protocol.
const MAX_PUBLISHED_LESSONS=100;
const STATUS=new Set(['requested','verified','approved','rejected','revoked']);
function entryId(kind,courseId,lessonId,cohortId,enrollmentRecordId,uid){
  for(const v of [courseId,cohortId,enrollmentRecordId,uid])L.identifier(v);
  if(kind!=='course')L.identifier(lessonId);
  return `${kind==='course'?'cc':'lc'}_${createHash('sha256').update(
    [kind,courseId,lessonId||'',cohortId,enrollmentRecordId,uid].join('\0')).digest('hex').slice(0,48)}`;
}
function stampDay(now){
  const d=now();if(!(d instanceof Date)||!Number.isFinite(d.getTime()))
    throw new Error('invalid_server_clock');
  return d.toISOString().slice(0,10);
}
function note(value,mandatory=false){
  if(typeof value!=='string'||value.length>1000||
    (mandatory&&value.trim().length<12))throw new Error('completion_note_required');
  return value.trim();
}
function checkRecord(row,id,inst,type){
  if(!row||row.recordId!==id||row.institutionId!==inst||
    row.kind!==type||!STATUS.has(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    typeof row.studentUid!=='string'||!row.studentUid||
    typeof row.enrollmentRecordId!=='string'||!row.enrollmentRecordId||
    typeof row.courseId!=='string'||!row.courseId||
    typeof row.cohortId!=='string'||!row.cohortId||
    (type==='lesson'&&(!row.lessonId||!Number.isSafeInteger(row.lessonRevision)))||
    (type==='course'&&(!Number.isSafeInteger(row.courseRevision)||
      !Number.isSafeInteger(row.lessonCount)||typeof row.lessonSetDigest!=='string')))
    throw new Error('completion_record_integrity_failed');
  return row;
}
function lessonSetDigest(course,lessons){
  if(!course||!Array.isArray(lessons)||lessons.length<1||
    lessons.length>MAX_PUBLISHED_LESSONS||
    lessons.some(x=>typeof x.recordId!=='string'||
      !Number.isSafeInteger(x.revision)||x.revision<1))
    throw new Error('completion_lesson_set_invalid');
  return createHash('sha256').update(JSON.stringify({courseId:course.recordId,
    revision:course.revision,lessons:lessons.map(x=>
      [x.recordId,x.revision]).sort((a,b)=>a[0].localeCompare(b[0]))})).digest('hex');
}
function publicRecord(row){
  if(!row)return null;
  return {recordId:row.recordId,kind:row.kind,status:row.status,
    revision:row.revision,courseId:row.courseId,lessonId:row.lessonId||null,
    cohortId:row.cohortId,studentUid:row.studentUid,
    requestedOn:row.requestedOn,studentNote:row.studentNote||'',
    verifierUid:row.verifierUid||null,verifierNote:row.verifierNote||null,
    approverUid:row.approverUid||null,reviewReason:row.reviewReason||null,
    completedOn:row.completedOn||null};
}
module.exports={SCOPE,MAX_PUBLISHED_LESSONS,entryId,stampDay,note,
  checkRecord,lessonSetDigest,publicRecord};
