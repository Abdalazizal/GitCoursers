'use strict';
/** Opt-in, UTC-calendar-date, internal deadline reminders. Never official marks. */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const PAGE_LIMIT=20;
const SCOPE='opt_in_training_deadline_in_app_reminders_only';
const STATES=new Set(['armed','delivered','cancelled','skipped']);
function subscriptionId(institutionId,assignmentId,cohortId,uid){
  L.identifier(institutionId,L.INST);L.identifier(assignmentId,L.HW);
  L.identifier(cohortId);L.identifier(uid,L.UID);
  return `tr_${createHash('sha256').update([institutionId,assignmentId,cohortId,uid].join('\0'))
    .digest('hex').slice(0,48)}`;
}
function dayUTC(now){
  const date=now();
  if(!(date instanceof Date)||!Number.isFinite(date.valueOf()))throw new Error('invalid_server_clock');
  return date.toISOString().slice(0,10);
}
function remindOn(dueOn){
  const date=L.date(dueOn);
  if(!date)throw new Error('training_reminder_no_due_date');
  return new Date(Date.parse(`${date}T00:00:00Z`)-86400000).toISOString().slice(0,10);
}
function validate(row,id,inst,uid){
  if(!row||row.subscriptionId!==id||row.institutionId!==inst||row.studentUid!==uid||
    !STATES.has(row.status)||row.subscriptionId!==subscriptionId(inst,row.assignmentId,row.cohortId,uid)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.assignmentRevision)||row.assignmentRevision<1||
    row.remindOn!==remindOn(row.dueOn)||
    !L.ID.test(row.courseId||'')||!L.ID.test(row.lessonId||'')||
    !L.ID.test(row.enrollmentRecordId||''))
    throw new Error('training_reminder_integrity_failed');
  return row;
}
function visible(row){return row?{
  subscriptionId:row.subscriptionId,assignmentId:row.assignmentId,courseId:row.courseId,
  lessonId:row.lessonId,cohortId:row.cohortId,dueOn:row.dueOn,remindOn:row.remindOn,
  status:row.status,revision:row.revision,
}:null;}
module.exports={PAGE_LIMIT,SCOPE,STATES,subscriptionId,dayUTC,remindOn,validate,visible};
