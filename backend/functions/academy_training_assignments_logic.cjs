'use strict';
/** Optional practice activities only: NEVER official marks, attendance, or certificates. */
const {createHash}=require('node:crypto');
const {safeExternalUrl}=require('./academy_workflow_logic.cjs');
const INST=/^[A-Za-z0-9_-]{3,80}$/;
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const HW=/^hw_[A-Za-z0-9_-]{22}$/;
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const STATUSES=new Set(['draft','submitted','published','rejected','revoked']);
function member(auth,inst,roles=['student','teacher','admin']){
  if(!INST.test(inst||'')||!auth||!UID.test(auth.uid||'')||
    auth.token?.institutionId!==inst||auth.token.email_verified!==true||
    !roles.includes(auth.token.role))throw new Error('permission_denied');
  return auth.token.role;
}
function assertTrustedIdentity(user,auth,inst){
  const role=member(auth,inst);
  if(!user||user.uid!==auth.uid||user.disabled||!user.emailVerified||
    user.customClaims?.institutionId!==inst||user.customClaims?.role!==role)
    throw new Error('permission_denied');
  return role;
}
function identifier(value,pattern=ID){
  if(typeof value!=='string'||!pattern.test(value))throw new Error('invalid_training_identifier');
  return value;
}
function revision(value,expected){
  if(!Number.isSafeInteger(value)||value<0||value!==expected)throw new Error('revision_conflict');
}
function date(value){
  if(value===''||value===null)return '';
  if(typeof value!=='string'||!/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(value)||value.startsWith('0000-'))
    throw new Error('invalid_training_date');
  const parsed=new Date(value+'T00:00:00Z');
  if(!Number.isFinite(parsed.getTime())||parsed.toISOString().slice(0,10)!==value)
    throw new Error('invalid_training_date');
  return value;
}
function assignmentProfile(input){
  const title=input.title, instructions=input.instructions,
    dueOn=date(input.dueOn??''),maxAttempts=input.maxAttempts??2;
  if(typeof title!=='string'||title.trim().length<3||title.length>160||
     typeof instructions!=='string'||instructions.trim().length<15||instructions.length>6000||
     !Number.isSafeInteger(maxAttempts)||maxAttempts<1||maxAttempts>3)
    throw new Error('invalid_training_assignment');
  return {title:title.trim(),instructions:instructions.trim(),dueOn,maxAttempts};
}
function answerProfile(input){
  const answerText=input.answerText??'',evidenceUrl=input.evidenceUrl??'';
  if(typeof answerText!=='string'||answerText.length>5000||
    typeof evidenceUrl!=='string'||evidenceUrl.length>1000||
    (!answerText.trim()&&!evidenceUrl)||
    (evidenceUrl&&!safeExternalUrl(evidenceUrl)))throw new Error('invalid_training_answer');
  return {answerText:answerText.trim(),evidenceUrl:evidenceUrl.trim()};
}
function feedbackProfile(input){
  if(!['return','reviewed'].includes(input.decision)||
    typeof input.feedback!=='string'||input.feedback.trim().length<10||
    input.feedback.length>2000)throw new Error('invalid_training_feedback');
  return {decision:input.decision,feedback:input.feedback.trim()};
}
function digest(row){
  // Firestore server timestamps are not part of the domain-state receipt.
  // Preserve insertion order of the trusted, server-built domain fields.
  const {createdAt,updatedAt,...domain}=row;
  return createHash('sha256').update(JSON.stringify(domain)).digest('hex');
}
function submissionId(assignmentId,uid){
  identifier(assignmentId,HW);identifier(uid,UID);
  return `s_${createHash('sha256').update(`${assignmentId}\0${uid}`).digest('hex').slice(0,48)}`;
}
function expectAssignment(row,id,inst){
  if(!row||row.assignmentId!==id||row.institutionId!==inst||
    !STATUSES.has(row.status)||!Number.isSafeInteger(row.revision)||row.revision<1||
    !UID.test(row.ownerUid||'')||!ID.test(row.lessonId||''))
    throw new Error('training_assignment_integrity_failed');
  return row;
}
function summary(row){
  return {assignmentId:row.assignmentId,lessonId:row.lessonId,title:row.title,
    instructions:row.instructions,dueOn:row.dueOn,maxAttempts:row.maxAttempts,
    status:row.status,revision:row.revision,ownerUid:row.ownerUid};
}
module.exports={member,assertTrustedIdentity,identifier,revision,date,assignmentProfile,answerProfile,
  feedbackProfile,digest,submissionId,expectAssignment,summary,INST,ID,HW,UID};
