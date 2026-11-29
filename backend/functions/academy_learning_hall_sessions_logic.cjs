'use strict';
/** Institution-governed EXTERNAL live meeting schedule; no claim that this
 * feature provides a video service or verifies attendance. */
const {createHash}=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const SCHEMA={
  list:['institutionId','courseId','lessonId','cohortId','action'],
  schedule:['institutionId','courseId','lessonId','cohortId','action','title','startsAt','endsAt','joinUrl'],
  update:['institutionId','courseId','lessonId','cohortId','action','sessionId','expectedRevision','title','startsAt','endsAt','joinUrl'],
  cancel:['institutionId','courseId','lessonId','cohortId','action','sessionId','expectedRevision','reason'],
};
const scope='scheduled_external_live_class_not_attendance_evidence';
const digest=row=>createHash('sha256').update(JSON.stringify(row)).digest('hex');
function meetingUrl(value){
  if(typeof value!=='string'||value.length>550)throw Error('invalid_live_meeting_url');
  let url;try{url=new URL(value);}catch{throw Error('invalid_live_meeting_url');}
  const host=url.hostname.toLowerCase();
  if(url.protocol!=='https:'||url.port||url.username||url.password||url.hash||
    !['meet.google.com','teams.microsoft.com','teams.live.com','whereby.com'].includes(host)&&
    !host.endsWith('.zoom.us')&&host!=='zoom.us')throw Error('unapproved_live_meeting_provider');
  if(!url.pathname||url.pathname==='/'||/[\u0000-\u001f<>]/.test(value))throw Error('invalid_live_meeting_url');
  return value;
}
function session(input){
  if(typeof input.title!=='string'||input.title.trim().length<5||input.title.length>140||
    /[<>\u0000-\u001f]/.test(input.title))throw Error('invalid_live_session_title');
  const start=Date.parse(input.startsAt),end=Date.parse(input.endsAt);
  if(typeof input.startsAt!=='string'||typeof input.endsAt!=='string'||
    !/^\d{4}-\d\d-\d\dT/.test(input.startsAt)||!/^\d{4}-\d\d-\d\dT/.test(input.endsAt)||
    !Number.isFinite(start)||!Number.isFinite(end)||start>=end||end-start>4*3600000)
    throw Error('invalid_live_session_time');
  return {title:input.title.trim(),startsAt:new Date(start).toISOString(),
    endsAt:new Date(end).toISOString(),joinUrl:meetingUrl(input.joinUrl)};
}
function request(value){
  if(!value||typeof value!=='object'||Array.isArray(value)||JSON.stringify(value).length>2500||
    !SCHEMA[value.action]||Object.keys(value).some(k=>!SCHEMA[value.action].includes(k)))
    throw Error('invalid_live_session_request');
  for(const key of ['institutionId','courseId','lessonId','cohortId']){
    if(typeof value[key]!=='string'||!ID.test(value[key]))throw Error('invalid_live_session_scope');
  }
  if(['schedule','update'].includes(value.action))session(value);
  if(['update','cancel'].includes(value.action)&&
    (typeof value.sessionId!=='string'||!ID.test(value.sessionId)||
      !Number.isSafeInteger(value.expectedRevision)||value.expectedRevision<1||value.expectedRevision>100000))
    throw Error('invalid_live_session_revision');
  if(value.action==='cancel'&&(typeof value.reason!=='string'||
      value.reason.trim().length<8||value.reason.length>300))throw Error('invalid_live_cancellation');
  return value;
}
function verify(row,id,r){
  if(!row||row.id!==id||row.institutionId!==r.institutionId||
    row.courseId!==r.courseId||row.lessonId!==r.lessonId||row.cohortId!==r.cohortId||
    row.scope!==scope||row.schemaVersion!==1||!['scheduled','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    typeof row.creatorUid!=='string'||!ID.test(row.creatorUid)||
    typeof row.updatedAt!=='string'||!Number.isFinite(Date.parse(row.updatedAt)))
    throw Error('live_session_integrity_failed');
  session(row);return row;
}
function view(row,role,time){
  const inWindow=time>=Date.parse(row.startsAt)-15*60000&&time<=Date.parse(row.endsAt);
  return {id:row.id,title:row.title,status:row.status,revision:row.revision,
    startsAt:row.startsAt,endsAt:row.endsAt,
    joinAllowed:row.status==='scheduled'&&inWindow,
    ...(role!=='student'||(row.status==='scheduled'&&inWindow)?{joinUrl:row.joinUrl}:{}),
    scope};
}
module.exports={scope,ID,request,session,meetingUrl,digest,verify,view};
