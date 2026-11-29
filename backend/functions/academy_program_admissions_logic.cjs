'use strict';
/** Program-specific admission applications. They are NOT verified SIS cohort
 * memberships, exam eligibility, or a credential-issuance source. */
const {createHash}=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const INSTITUTION=/^[A-Za-z0-9_-]{3,80}$/;
const ACTION_FIELDS={
  directory:['cursor'],my:['programId'],apply:['programId','expectedRevision'],
  cancel:['programId','expectedRevision'],stats:['programId'],
  messages:['programId','cursor'],markRead:['programId','messageId'],
  queue:['programId'],promoteNext:['programId','studentUid','expectedRevision'],
  roster:['programId','cursor'],admit:['programId','studentUid','expectedRevision'],
  reject:['programId','studentUid','expectedRevision','reason'],
  revoke:['programId','studentUid','expectedRevision','reason'],
  registrationStatus:['programId','cohortId','studentUid','expectedRevision'],
  registrationCohorts:['programId','cursor','studentUid','expectedRevision'],
  cohortWeek:['programId','cohortId','fromDate','studentUid','expectedRevision'],
  cohortOptions:['programId','cursor'],
  cohortMy:['programId'],
  cohortRequest:['programId','cohortId','expectedRevision'],
  cohortCancel:['programId','expectedRevision'],
  cohortRequests:['programId','cursor'],
  cohortDecline:['programId','studentUid','expectedRevision','reason'],
  cohortStage:['programId','studentUid','expectedRevision'],
};
const STUDENT_ACTIONS=new Set(['my','apply','cancel','messages','markRead',
  'cohortOptions','cohortMy','cohortRequest','cohortCancel']);
const ADMIN_ACTIONS=new Set(['roster','admit','reject','revoke','queue','promoteNext',
  'cohortRequests','cohortDecline','cohortStage']);
const MAX_ACTIVE=250000;
const PAGE_SIZE=25;
function assertId(value){if(typeof value!=='string'||!ID.test(value))throw new Error('invalid_identifier');return value;}
function assertUid(value){if(typeof value!=='string'||!UID.test(value))throw new Error('invalid_student');return value;}
function assertRequest(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||
      !Object.hasOwn(ACTION_FIELDS,input.action)||
      typeof input.institutionId!=='string'||!INSTITUTION.test(input.institutionId)||
      Object.keys(input).some(key=>!['institutionId','action','expectedActorUid',
        ...ACTION_FIELDS[input.action]].includes(key)))throw new Error('invalid_program_request');
  if(input.expectedActorUid!==undefined)assertUid(input.expectedActorUid);
  if(input.programId!==undefined)assertId(input.programId);
  if(input.cursor!==undefined&&input.cursor!==null) {
    if(input.action==='messages'){
      if(!/^\d{12}$/.test(input.cursor))throw new Error('invalid_message_id');
    } else (input.action==='roster'?assertUid:assertId)(input.cursor);
  }
  if(input.messageId!==undefined&&
      (typeof input.messageId!=='string'||!/^\d{12}$/.test(input.messageId)))
    throw new Error('invalid_message_id');
  if(input.studentUid!==undefined)assertUid(input.studentUid);
  if(input.cohortId!==undefined)assertId(input.cohortId);
  if(['registrationStatus','cohortWeek','cohortRequest'].includes(input.action)&&
      input.cohortId===undefined)
    throw new Error('invalid_course_context');
  if(input.action==='cohortWeek'&&
      (typeof input.fromDate!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(input.fromDate)))
    throw new Error('invalid_calendar_date');
  if(input.expectedRevision!==undefined&&(!Number.isSafeInteger(input.expectedRevision)||
      input.expectedRevision<1))throw new Error('invalid_revision');
  if(['cancel','admit','reject','revoke','promoteNext','cohortCancel',
       'cohortDecline','cohortStage'].includes(input.action)&&
      input.expectedRevision===undefined)throw new Error('invalid_revision');
  if(['reject','revoke','cohortDecline'].includes(input.action)&&
      (typeof input.reason!=='string'||input.reason.trim().length<8||
       input.reason.length>500))throw new Error('reason_required');
  if(input.action==='markRead'&&input.messageId===undefined)throw new Error('invalid_message_id');
  if(['promoteNext','cohortDecline','cohortStage'].includes(input.action)&&
      input.studentUid===undefined)throw new Error('invalid_student');
  if(input.action!=='directory'&&input.programId===undefined)throw new Error('invalid_program_request');
}
function assertActor(auth,user,input){
  const role=auth?.token?.role;
  if(!auth?.uid||!UID.test(auth.uid)||auth.token.email_verified!==true||
      auth.token.institutionId!==input.institutionId||
      input.expectedActorUid!==undefined&&input.expectedActorUid!==auth.uid||
      !user||user.uid!==auth.uid||user.disabled||!user.emailVerified||
      user.customClaims?.institutionId!==input.institutionId||
      user.customClaims?.role!==role||!['student','teacher','admin'].includes(role))
    throw new Error('permission_denied');
  if(STUDENT_ACTIONS.has(input.action)&&role!=='student'||
     ADMIN_ACTIONS.has(input.action)&&role!=='admin'||
     input.action==='stats'&&role==='student'||
     ['registrationStatus','registrationCohorts','cohortWeek'].includes(input.action)&&
       !['student','admin'].includes(role))
    throw new Error('permission_denied');
}
function assertApplicant(user,uid,institutionId){
  if(!user||user.uid!==uid||user.disabled||!user.emailVerified||
      user.customClaims?.institutionId!==institutionId||
      user.customClaims?.role!=='student')throw new Error('unverified_program_student');
}
function active(status){return ['pending','waitlisted','admitted'].includes(status);}
function counter(raw,programId,institutionId){
  if(raw==null)return {schemaVersion:1,programId,institutionId,
    activeCount:0,admittedCount:0,waitlistedCount:0};
  if(raw.schemaVersion!==1||raw.programId!==programId||
      raw.institutionId!==institutionId||
      ![raw.activeCount,raw.admittedCount,raw.waitlistedCount].every(n=>
        Number.isSafeInteger(n)&&n>=0&&n<=MAX_ACTIVE)||
      raw.admittedCount+raw.waitlistedCount>raw.activeCount)
    throw new Error('program_counter_integrity_failed');
  return {...raw};
}
function todayUtc(now){
  const date=now();
  if(!(date instanceof Date)||Number.isNaN(date.valueOf()))throw new Error('invalid_server_clock');
  return date.toISOString().slice(0,10);
}
function assertOpenProgram(row,institutionId,programId,day,phase='apply'){
  if(!row||row.institutionId!==institutionId||row.recordId!==programId||
      row.type!=='program'||row.status!=='published')throw new Error('program_not_published');
  if(!Number.isSafeInteger(row.seatCapacity)||row.seatCapacity<1||
      row.seatCapacity>100000)throw new Error('program_capacity_not_configured');
  const validDate=value=>typeof value==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(value)&&
    !value.startsWith('0000-')&&!Number.isNaN(Date.parse(value+'T00:00:00Z'))&&
    new Date(value+'T00:00:00Z').toISOString().slice(0,10)===value;
  if(!validDate(row.startDate)||!validDate(row.endDate)||
      (row.enrollmentDeadline&&!validDate(row.enrollmentDeadline))||
      row.startDate>row.endDate)throw new Error('program_invalid_dates');
  if(day>row.endDate || phase==='apply'&&day>(row.enrollmentDeadline||row.startDate))
    throw new Error('program_enrollment_closed');
  return row;
}
/** Advisory catalogue state. A successful apply/admit always re-checks the
 * programme, capacity, and today's UTC date inside its own transaction. */
function directoryState(row,counts,day){
  if(!Number.isSafeInteger(row.seatCapacity)||row.seatCapacity<1||
      row.seatCapacity>100000)return 'unconfigured';
  if(typeof day!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(day)||
      typeof row.startDate!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(row.startDate)||
      typeof row.endDate!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(row.endDate)||
      row.startDate>row.endDate)return 'unavailable';
  const deadline=row.enrollmentDeadline||row.startDate;
  if(typeof deadline!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(deadline))
    return 'unavailable';
  if(day>row.endDate||day>deadline)return 'closed';
  return counts.admittedCount>=row.seatCapacity?'waitlist':'open';
}
const DIGEST_FIELDS=['institutionId','programId','studentUid','status',
  'revision','requestedOn','lastActorUid','lastReason'];
function digest(row){
  const canonical={};
  for(const key of DIGEST_FIELDS)canonical[key]=row[key]??null;
  return createHash('sha256').update(JSON.stringify(canonical)).digest('hex');
}
function planTransition(action,previous,capacity,{actorUid,studentUid,reason='',today,expectedRevision}){
  const current=counter(capacity,capacity.programId,capacity.institutionId);
  const before=previous?.status;
  if(action==='apply'){
    if(previous&&active(before))return {unchanged:true,record:previous,capacity:current};
    if(previous && (!Number.isSafeInteger(expectedRevision)||
      previous.revision!==expectedRevision))throw new Error('revision_conflict');
    if(current.activeCount>=MAX_ACTIVE)throw new Error('program_application_limit');
    const status=current.admittedCount>=current.seatCapacity?'waitlisted':'pending';
    const record={institutionId:current.institutionId,programId:current.programId,
      studentUid,status,revision:(previous?.revision||0)+1,
      requestedOn:today,lastActorUid:actorUid,lastReason:null};
    return {record,capacity:{...current,activeCount:current.activeCount+1,
      waitlistedCount:current.waitlistedCount+(status==='waitlisted'?1:0)}};
  }
  if(!previous)throw new Error('application_not_found');
  if(previous.revision!==expectedRevision)throw new Error('revision_conflict');
  if(!active(before))throw new Error('application_closed');
  let status;
  if(action==='cancel')status='cancelled';
  else if(action==='reject'&&before!=='admitted')status='rejected';
  else if(action==='revoke'&&before==='admitted')status='revoked';
  else if(action==='admit'){
    if(before==='admitted')throw new Error('application_already_admitted');
    status=current.admittedCount>=current.seatCapacity?'waitlisted':'admitted';
    if(before==='waitlisted'&&status==='waitlisted')throw new Error('program_capacity_exceeded');
  } else throw new Error('invalid_transition');
  const isTerminal=!active(status);
  const record={...previous,status,revision:previous.revision+1,
    lastActorUid:actorUid,lastReason:reason.trim()||null};
  const updated={...current,
    activeCount:current.activeCount-(isTerminal?1:0),
    admittedCount:current.admittedCount+(status==='admitted'?1:0)-(before==='admitted'?1:0),
    waitlistedCount:current.waitlistedCount+(status==='waitlisted'?1:0)-
      (before==='waitlisted'?1:0)};
  if(updated.activeCount<0||updated.admittedCount<0||updated.waitlistedCount<0)
    throw new Error('program_counter_integrity_failed');
  return {record,capacity:updated};
}
module.exports={assertRequest,assertId,assertUid,assertActor,assertApplicant,
  assertOpenProgram,todayUtc,directoryState,active,counter,digest,planTransition,PAGE_SIZE,MAX_ACTIVE};
