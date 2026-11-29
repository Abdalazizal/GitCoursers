'use strict';
/** Moderated, institution-scoped discussion. It is never official participation,
 * attendance, assessment, or completion evidence. All bodies are plain text.
 */
const {createHash}=require('node:crypto');
const {identifier}=require('./academy_training_assignments_logic.cjs');
const hash=(value)=>createHash('sha256').update(value).digest('hex');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const ALLOWED={
  list:['institutionId','courseId','lessonId','cohortId','action','afterId'],
  post:['institutionId','courseId','lessonId','cohortId','action','text'],
  edit:['institutionId','courseId','lessonId','cohortId','action','postId','expectedRevision','text'],
  remove:['institutionId','courseId','lessonId','cohortId','action','postId','expectedRevision'],
  report:['institutionId','courseId','lessonId','cohortId','action','postId','reason'],
  reports:['institutionId','courseId','lessonId','cohortId','action'],
  resolveReport:['institutionId','courseId','lessonId','cohortId','action','reportId','expectedRevision','decision','reason'],
  moderate:['institutionId','courseId','lessonId','cohortId','action','postId','expectedRevision','decision','reason'],
  // V6.207: a teacher features a helpful published contribution (or removes
  // the mark). It highlights the post for the cohort; it is not a grade.
  feature:['institutionId','courseId','lessonId','cohortId','action','postId','expectedRevision','decision','reason'],
};
const PUBLIC_SCOPE='moderated_discussion_not_official_evidence';
function validReason(reason){return typeof reason==='string'&&reason.trim().length>=8&&reason.length<=300&&
  !/[<>\u0000-\u0008\u000b-\u001f\u007f]/u.test(reason)&&!/\b(?:https?:\/\/|www\.|data:|javascript:)/iu.test(reason);}
function request(value){
  if(!value||typeof value!=='object'||Array.isArray(value)||JSON.stringify(value).length>4200||
    typeof value.action!=='string'||!Object.hasOwn(ALLOWED,value.action)||Object.keys(value).some(k=>!ALLOWED[value.action].includes(k)))
    throw Error('invalid_discussion_request');
  for(const name of ['institutionId','courseId','lessonId','cohortId']){
    if(typeof value[name]!=='string'||!ID.test(value[name]))throw Error('invalid_discussion_scope');
  }
  if(['edit','remove','report','moderate','feature'].includes(value.action)&&
    (typeof value.postId!=='string'||!ID.test(value.postId)))throw Error('invalid_discussion_post_id');
  if(['edit','remove','moderate','feature'].includes(value.action)&&
    (!Number.isSafeInteger(value.expectedRevision)||value.expectedRevision<1||value.expectedRevision>100000))
    throw Error('invalid_discussion_revision');
  if(['post','edit'].includes(value.action))validateText(value.text);
  if(value.action==='moderate'){
    if(!['approve','reject','hide'].includes(value.decision)||
      !validReason(value.reason))
      throw Error('invalid_discussion_moderation');
  }
  if(value.action==='feature'&&
    (!['feature','unfeature'].includes(value.decision)||!validReason(value.reason)))
    throw Error('invalid_discussion_feature');
  if(value.action==='resolveReport'){
    if(typeof value.reportId!=='string'||!ID.test(value.reportId)||
      !Number.isSafeInteger(value.expectedRevision)||value.expectedRevision<1||value.expectedRevision>100000||
      !['dismiss','confirm'].includes(value.decision)||!validReason(value.reason))throw Error('invalid_discussion_report_decision');
  }
  if(value.action==='report'&&
    !validReason(value.reason))
    throw Error('invalid_discussion_report');
  if(value.afterId!==undefined&&(value.action!=='list'||typeof value.afterId!=='string'||!ID.test(value.afterId)))
    throw Error('invalid_discussion_cursor');
  return value;
}
function validateText(text){
  if(typeof text!=='string'||text.trim().length<3||text.length>1500||
    /[<>\u0000-\u0008\u000b-\u001f\u007f]/u.test(text)||/\b(?:https?:\/\/|www\.|data:|javascript:)/iu.test(text))
    throw Error('invalid_discussion_text');
  return text.trim();
}
function threadId(courseId,lessonId,cohortId){
  identifier(courseId);identifier(lessonId);identifier(cohortId);
  return `lhd_${hash([courseId,lessonId,cohortId].join('\u0000')).slice(0,48)}`;
}
function canonical(value){
  if(Array.isArray(value))return `[${value.map(canonical).join(',')}]`;
  if(value&&typeof value==='object')return `{${Object.keys(value).sort().map(k=>JSON.stringify(k)+':'+canonical(value[k])).join(',')}}`;
  return JSON.stringify(value);
}
const digest=(row)=>hash(canonical(row));
function validatePost(row,id,r){
  if(!row||row.id!==id||row.schemaVersion!==1||row.scope!==PUBLIC_SCOPE||
    row.institutionId!==r.institutionId||row.courseId!==r.courseId||
    row.lessonId!==r.lessonId||row.cohortId!==r.cohortId||
    !ID.test(row.ownerUid||'')||!['pending','published','rejected','hidden','deleted'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>100000||
    typeof row.text!=='string'||row.text.length>1500||
    typeof row.createdAt!=='string'||!Number.isFinite(Date.parse(row.createdAt))||
    typeof row.updatedAt!=='string'||!Number.isFinite(Date.parse(row.updatedAt))||
    typeof row.enrollmentRecordId!=='string'||row.enrollmentRecordId.length>160||
    (row.featured!==undefined&&typeof row.featured!=='boolean'))
    throw Error('discussion_record_integrity_failed');
  return row;
}
function publicPost(row,staff,uid){return {
  id:row.id,status:row.status,revision:row.revision,text:row.text,
  own:row.ownerUid===uid,authorLabel:row.ownerUid===uid?'أنا':'مشارك',
  featured:row.featured===true&&row.status==='published',
  createdAt:row.createdAt,updatedAt:row.updatedAt,
  ...(staff?{ownerUid:row.ownerUid,reviewedBy:row.reviewedBy||'',moderationReason:row.moderationReason||'',
    featuredBy:row.featuredBy||'',featureReason:row.featureReason||''}:{})
};}
module.exports={ID,PUBLIC_SCOPE,request,validateText,threadId,digest,validatePost,publicPost,hash};
