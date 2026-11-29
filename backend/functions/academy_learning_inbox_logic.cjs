'use strict';
/** Durable, private in-app notifications for internal course-completion events.
 *  Never an SMS, push notification, official grade, or course credential. */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const D=require('./academy_learning_notice_digest.cjs');
const Delivery=require('./academy_learning_delivery_record.cjs');
const PAGE=10;
const SCOPE='private_internal_course_completion_in_app_notifications_only';
const TYPES=new Set(['requestLesson','verifyLesson','approveLesson','rejectLesson',
  'revokeLesson','approveCourse','revokeCourse',
  'trainingFeedbackReturned','trainingFeedbackReviewed','trainingDueSoon',
  'prerequisiteUnlocked','calendarReminder']);
function notificationId(recordId,revision,recipientUid){
  L.identifier(recordId);L.identifier(recipientUid,L.UID);
  if(!Number.isSafeInteger(revision)||revision<1)throw new Error('invalid_notification_revision');
  return `ln_${createHash('sha256').update([recordId,revision,recipientUid].join('\0'))
    .digest('hex').slice(0,48)}`;
}
function validate(row,id,institutionId,recipientUid){
  if(!row||row.notificationId!==id||row.institutionId!==institutionId||
    row.recipientUid!==recipientUid||!TYPES.has(row.eventType)||
    !['unread','read'].includes(row.status)||!Number.isSafeInteger(row.revision)||
    row.revision<1||!Number.isSafeInteger(row.sourceRevision)||row.sourceRevision<1||
    !row.courseId||(!row.cohortId&&row.eventType!=='calendarReminder')||!row.sourceRecordId||
    (row.eventType==='calendarReminder'&&(!L.ID.test(row.weekId||'')||!Number.isSafeInteger(row.eventStartAtMs)||row.eventStartAtMs<=0))||
    row.notificationId!==notificationId(row.sourceRecordId,row.sourceRevision,recipientUid)||
    typeof row.createdOn!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(row.createdOn)||
    (row.status==='read'?!row.readOn:!!row.readOn)||
    (row.eventType==='trainingDueSoon'&&(!L.HW.test(row.assignmentId||'')||
      !row.dueOn||L.date(row.dueOn)!==row.dueOn)))
    throw new Error('learning_notification_integrity_failed');
  return row;
}
function publicRow(row){return {
  notificationId:row.notificationId,eventType:row.eventType,
  status:row.status,revision:row.revision,courseId:row.courseId,
  lessonId:row.lessonId||null,cohortId:row.cohortId,
  createdOn:row.createdOn,readOn:row.readOn||null,
  assignmentId:row.assignmentId||null,dueOn:row.dueOn||null,
  ...(row.eventType==='calendarReminder'?{weekId:row.weekId,eventStartAtMs:row.eventStartAtMs}:{}),
};}
function append(tx,root,source,action,recipientUid,actorUid,serverTimestamp,day){
  if(!TYPES.has(action))throw new Error('invalid_notification_type');
  L.identifier(recipientUid,L.UID);
  L.identifier(actorUid,L.UID);
  const id=notificationId(source.recordId,source.revision,recipientUid);
  const row={notificationId:id,institutionId:root.id,recipientUid,
    eventType:action,courseId:source.courseId,lessonId:source.lessonId||null,
    cohortId:source.cohortId,sourceRecordId:source.recordId,
    sourceRevision:source.revision,status:'unread',revision:1,createdOn:day,
    readOn:null,
    ...(action==='calendarReminder'?{weekId:source.weekId,eventStartAtMs:source.eventStartAtMs}:{}),
    ...(source.assignmentId?{assignmentId:source.assignmentId,dueOn:source.dueOn}:{}),};
  tx.create(root.collection('academy_learning_notifications').doc(id),
    {...row,createdAt:serverTimestamp()});
  tx.create(root.collection('academy_learning_notification_audit').doc(`${id}_r1`),{
    recordId:id,revision:1,digest:D.digest(row),action:'create',
    actorUid,at:serverTimestamp(),schemaVersion:2});
  Delivery.append(tx,root,row);
  return row;
}
module.exports={PAGE,SCOPE,TYPES,notificationId,validate,publicRow,append};
