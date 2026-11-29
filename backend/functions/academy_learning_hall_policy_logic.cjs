'use strict';
/** Course/lesson-level learning hall controls. These are restrictive presentation
 * and licensing policies, NEVER academic completion or enrollment authority.
 */
const {createHash}=require('node:crypto');
const {identifier}=require('./academy_training_assignments_logic.cjs');
const FLAGS=['videoEnabled','audioEnabled','pdfEnabled','notesEnabled',
  'allowDownload','allowOffline','allowExport','allowAssistant','allowLiveSessions',
  'allowStudentComments','requireCaptions','requireActivityReview'];
const NUMBERS=['maxPlaybackSpeed','maxDownloads','offlineDays','maxFileMiB'];
const DEFAULT=Object.freeze({videoEnabled:true,audioEnabled:true,pdfEnabled:true,
  notesEnabled:true,allowDownload:true,allowOffline:false,allowExport:true,
  allowAssistant:false,allowLiveSessions:false,allowStudentComments:false,
  requireCaptions:false,requireActivityReview:false,maxPlaybackSpeed:1.5,
  maxDownloads:50,offlineDays:0,maxFileMiB:24});
const ACTIONS=new Set(['get','propose','pending','decide']);
const KEY=/^[A-Za-z0-9_-]{1,120}$/;
function canonical(value){
  if(Array.isArray(value))return `[${value.map(canonical).join(',')}]`;
  if(value&&typeof value==='object')return `{${Object.keys(value).sort().map(k=>JSON.stringify(k)+':'+canonical(value[k])).join(',')}}`;
  return JSON.stringify(value);
}
const digest=(value)=>createHash('sha256').update(canonical(value)).digest('hex');
function profile(source){
  if(!source||typeof source!=='object'||Array.isArray(source)||
    Object.keys(source).sort().join('|')!==[...FLAGS,...NUMBERS].sort().join('|'))
    throw Error('invalid_learning_hall_policy_fields');
  for(const name of FLAGS)if(typeof source[name]!=='boolean')throw Error('invalid_learning_hall_policy_flag');
  if(![1,1.25,1.5,1.75,2].includes(source.maxPlaybackSpeed)||
    !Number.isSafeInteger(source.maxDownloads)||source.maxDownloads<0||source.maxDownloads>50||
    !Number.isSafeInteger(source.offlineDays)||source.offlineDays<0||source.offlineDays>30||
    !Number.isSafeInteger(source.maxFileMiB)||source.maxFileMiB<1||source.maxFileMiB>48)
    throw Error('invalid_learning_hall_policy_limit');
  if((source.allowOffline&&!source.allowDownload)||
    (!source.allowDownload&&source.maxDownloads!==0)||
    (source.allowDownload&&source.maxDownloads===0)||
    (!source.allowOffline&&source.offlineDays!==0)||
    (source.allowOffline&&source.offlineDays===0))throw Error('invalid_learning_hall_policy_dependency');
  return Object.fromEntries([...FLAGS,...NUMBERS].map(k=>[k,source[k]]));
}
function id(courseId,lessonId=''){
  identifier(courseId);if(lessonId)identifier(lessonId);
  return `lhp_${digest(`${courseId}\0${lessonId}`).slice(0,48)}`;
}
function request(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>12000||!ACTIONS.has(input.action))throw Error('invalid_learning_hall_policy_request');
  if(typeof input.institutionId!=='string'||!KEY.test(input.institutionId)||
    typeof input.courseId!=='string'||!KEY.test(input.courseId))throw Error('invalid_learning_hall_policy_id');
  const lessonId=input.lessonId||'';
  if(input.cohortId!==undefined&&(typeof input.cohortId!=='string'||!KEY.test(input.cohortId)))
    throw Error('invalid_learning_hall_policy_cohort');
  if(typeof lessonId!=='string'||(lessonId&&!KEY.test(lessonId)))throw Error('invalid_learning_hall_policy_id');
  const allowed={get:['institutionId','courseId','lessonId','cohortId','action'],
    propose:['institutionId','courseId','lessonId','action','expectedRevision','settings','reason'],
    pending:['institutionId','courseId','lessonId','action'],
    decide:['institutionId','courseId','lessonId','action','requestId','expectedRevision','decision','decisionReason']};
  if(Object.keys(input).some(k=>!allowed[input.action].includes(k)))throw Error('unexpected_learning_hall_policy_field');
  if(input.action==='propose'){
    if(!Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<0||input.expectedRevision>100000)
      throw Error('invalid_learning_hall_policy_revision');
    profile(input.settings);
    if(typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500)
      throw Error('learning_hall_policy_reason_required');
  }
  if(input.action==='decide'){
    if(typeof input.requestId!=='string'||!KEY.test(input.requestId)||
      !Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<1||
      !['approve','reject','cancel'].includes(input.decision))throw Error('invalid_learning_hall_policy_decision');
    if(input.decision==='reject'&&(typeof input.decisionReason!=='string'||input.decisionReason.trim().length<8||input.decisionReason.length>400))
      throw Error('learning_hall_policy_rejection_reason_required');
  }
  return {...input,lessonId};
}
function verifyPolicy(row,refId,inst,courseId,lessonId){
  if(!row)return null;
  if(row.id!==refId||row.institutionId!==inst||row.courseId!==courseId||
    row.lessonId!==lessonId||row.schemaVersion!==1||row.status!=='approved'||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>100000||
    typeof row.reviewerUid!=='string'||typeof row.requestId!=='string'||
    typeof row.digest!=='string'||row.digest!==digest(profile(row.settings)))
    throw Error('learning_hall_policy_integrity_failed');
  return row;
}
function effective(course,lesson){
  const config=profile({...DEFAULT,...(course?.settings||{}),...(lesson?.settings||{})});
  return {settings:config,courseRevision:course?.revision||0,lessonRevision:lesson?.revision||0,
    scope:'approved_learning_hall_controls_not_official_learning_evidence'};
}
module.exports={FLAGS,NUMBERS,DEFAULT,profile,id,digest,request,verifyPolicy,effective};
