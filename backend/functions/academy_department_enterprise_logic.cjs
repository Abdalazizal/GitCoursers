'use strict';
/** Authoritative-by-server institutional authoring. The evidence is an internal
 * administrator approval, not an attestation by an external SIS/HR system. */
const {createHash}=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const INST=/^[A-Za-z0-9_-]{3,80}$/;
const TYPES=new Set(['staff','resource','plan','review','term','holiday',
  'cohort','enrollment','session','exception']);
const RIGHTS=new Set(['view','edit','approve','schedule','enroll','export']);
const FIELDS={
  staff:['title','userUid','role','weeklyCapacityHours'],
  resource:['title','kind','capacityStudents','units','location'],
  plan:['title','startDate','endDate','termId','cohortId','plannedHours',
    'budgetAmount','currency','deliverables','ownerStaffId','progress'],
  review:['title','planId','reviewedOn','dueDate','score','finding','correctiveAction',
    'ownerStaffId','progress'],
  term:['title','startDate','endDate','timeZone'],
  holiday:['title','termId','date','reason'],
  cohort:['title','termId','specializationId','trackId','capacityStudents'],
  enrollment:['studentUid','cohortId','enrolledOn','sourceReference'],
  session:['title','termId','cohortId','trackId','staffId','resourceId','weekday',
    'startMinute','endMinute'],
  exception:['sessionId','date','newDate','action','reason','startMinute','endMinute','resourceId'],
};
function assertId(value){if(typeof value!=='string'||!ID.test(value))throw new Error('invalid_identifier');return value;}
function assertInstitution(value){if(typeof value!=='string'||!INST.test(value))throw new Error('invalid_institution');return value;}
function assertUid(value){if(typeof value!=='string'||!UID.test(value))throw new Error('invalid_user');return value;}
function text(value,max=180,min=1){return typeof value==='string'&&value.trim().length>=min&&value.length<=max&&!/[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(value);}
function integer(value,min,max){return Number.isSafeInteger(value)&&value>=min&&value<=max;}
function validDate(value){
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
  const date=new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf())&&date.toISOString().slice(0,10)===value;
}
function dayOfWeek(value){if(!validDate(value))throw new Error('invalid_calendar_date');
  const day=new Date(`${value}T00:00:00Z`).getUTCDay();return day===0?7:day;}
function inDateRange(date,start,end){return validDate(date)&&date>=start&&date<=end;}
function idOf(value){return typeof value==='string'&&ID.test(value);}
function timeRange(s,e){return integer(s,0,1439)&&integer(e,1,1440)&&e>s;}
function validatePayload(type,p){
  if(!TYPES.has(type)||!p||typeof p!=='object'||Array.isArray(p)||
      JSON.stringify(p).length>5000||Object.keys(p).some(k=>!FIELDS[type].includes(k)))
    throw new Error('invalid_operational_payload');
  const title=type==='enrollment'||type==='exception'?true:text(p.title);
  let okay=title;
  switch(type){
    case 'staff': okay&&=UID.test(p.userUid||'')&&['head','teacher','coordinator','advisor'].includes(p.role)
      &&integer(p.weeklyCapacityHours,0,60);break;
    case 'resource': okay&&=['classroom','lab','online','equipment'].includes(p.kind)&&
      integer(p.capacityStudents,0,10000)&&integer(p.units,1,1000)&&text(p.location,180,0);break;
    case 'plan': okay&&=validDate(p.startDate)&&validDate(p.endDate)&&p.startDate<=p.endDate&&
      (p.termId==null||idOf(p.termId))&&(p.cohortId==null||idOf(p.cohortId))&&
      integer(p.plannedHours,1,100000)&&integer(p.budgetAmount,0,1000000000)&&
      /^[A-Z]{3}$/.test(p.currency||'')&&text(p.deliverables,2000,0)&&
      (!p.ownerStaffId||idOf(p.ownerStaffId))&&
      ['planned','in_progress','completed'].includes(p.progress)&&
      (p.progress!=='completed'||text(p.deliverables,2000));break;
    case 'review': okay&&=validDate(p.reviewedOn)&&validDate(p.dueDate)&&
      (p.planId==null||idOf(p.planId))&&
      integer(p.score,0,100)&&text(p.finding,2000,0)&&text(p.correctiveAction,2000,0)&&
      (!p.ownerStaffId||idOf(p.ownerStaffId))&&['open','in_progress','closed'].includes(p.progress)&&
      (p.progress!=='closed'||text(p.correctiveAction,2000));break;
    case 'term': {
      let zone=false;
      try{new Intl.DateTimeFormat('en-US',{timeZone:p.timeZone});zone=true;}catch(_){/* invalid */}
      okay&&=validDate(p.startDate)&&validDate(p.endDate)&&p.startDate<=p.endDate&&zone&&
        p.endDate.slice(0,4)-p.startDate.slice(0,4)<=3;break;
    }
    case 'holiday': okay&&=idOf(p.termId)&&validDate(p.date)&&text(p.reason,600);break;
    case 'cohort': okay&&=idOf(p.termId)&&idOf(p.specializationId)&&
      (p.trackId==null||idOf(p.trackId))&&
      integer(p.capacityStudents,1,10000);break;
    case 'enrollment': okay&&=UID.test(p.studentUid||'')&&idOf(p.cohortId)&&
      validDate(p.enrolledOn)&&text(p.sourceReference,160,8);break;
    case 'session': okay&&=idOf(p.termId)&&idOf(p.cohortId)&&
      (p.trackId==null||idOf(p.trackId))&&idOf(p.staffId)&&
      idOf(p.resourceId)&&integer(p.weekday,1,7)&&timeRange(p.startMinute,p.endMinute);break;
    case 'exception': okay&&=idOf(p.sessionId)&&validDate(p.date)&&
      ['cancel','move'].includes(p.action)&&text(p.reason,600,10)&&
      (p.action==='cancel'?p.startMinute==null&&p.endMinute==null&&
        p.resourceId==null&&p.newDate==null:
        timeRange(p.startMinute,p.endMinute)&&(!p.resourceId||idOf(p.resourceId))&&
        (p.newDate==null||validDate(p.newDate)));break;
    default:break;
  }
  if(!okay)throw new Error('invalid_operational_payload');
  return {...p};
}
function assertActor(auth,institutionId,role){
  assertInstitution(institutionId);const uid=assertUid(auth?.uid);
  if(auth.token?.email_verified!==true||auth.token?.institutionId!==institutionId||
     !['teacher','admin'].includes(auth.token.role)||
     (role==='admin'&&auth.token.role!=='admin'))throw new Error('permission_denied');
  return uid;
}
function assertAccess(auth,grant,departmentId,right){
  if(!RIGHTS.has(right)||!grant||grant.departmentId!==departmentId||
     grant.userUid!==auth.uid||grant.active!==true||
     !Array.isArray(grant.rights)||!grant.rights.includes(right)||
     (right==='approve'&&auth.token.role!=='admin'))throw new Error('department_permission_denied');
}
function validateGrant(input,target){
  assertInstitution(input.institutionId);assertId(input.departmentId);assertUid(input.userUid);
  if(!target||target.uid!==input.userUid||target.disabled||!target.emailVerified||
    target.customClaims?.institutionId!==input.institutionId||
    !['teacher','admin'].includes(target.customClaims.role)||
    !Array.isArray(input.rights)||input.rights.length>RIGHTS.size||
    new Set(input.rights).size!==input.rights.length||
    input.rights.some(x=>!RIGHTS.has(x))||
    (input.rights.includes('approve')&&target.customClaims.role!=='admin')||
    (input.rights.some(r=>r!=='view')&&!input.rights.includes('view'))||
    !integer(input.expectedRevision,0,1000000)||
    typeof input.active!=='boolean')throw new Error('invalid_department_grant');
  return {institutionId:input.institutionId,departmentId:input.departmentId,
    userUid:input.userUid,rights:[...input.rights].sort(),active:input.active};
}
function assertIdentity(user,uid,institutionId,kind){
  if(!user||user.uid!==uid||user.disabled||!user.emailVerified||
    user.customClaims?.institutionId!==institutionId||
    !(['teacher','admin'].includes(user.customClaims.role)&&kind==='staff'||
      user.customClaims.role==='student'&&kind==='enrollment'))
    throw new Error('unverified_department_identity');
}
function planSave(auth,input,previous){
  const actor=assertActor(auth,input?.institutionId);
  assertId(input.departmentId);assertId(input.recordId);
  if(!input||Object.keys(input).some(k=>!['institutionId','departmentId','recordId',
      'type','payload','mode','reason','expectedRevision'].includes(k))||
      !integer(input.expectedRevision,0,1000000)||
      !TYPES.has(input.type)||!['upsert','retire'].includes(input.mode))throw new Error('invalid_operational_payload');
  const rev=previous?.revision||0;
  if(input.expectedRevision!==rev)throw new Error('revision_conflict');
  if(previous&&(previous.institutionId!==input.institutionId||
      previous.departmentId!==input.departmentId||previous.recordId!==input.recordId||
      previous.type!==input.type))throw new Error('immutable_identity');
  if(previous?.workflowStatus==='submitted')throw new Error('under_review');
  if(previous?.current?.active===false)throw new Error('retired_record_final');
  if(previous?.current?.active&&input.type==='enrollment'&&input.mode==='upsert'&&
    (previous.current.cohortId!==input.payload?.cohortId||
     previous.current.studentUid!==input.payload?.studentUid))
    throw new Error('enrollment_identity_immutable');
  if(previous?.current?.active&&input.type==='staff'&&input.mode==='upsert'&&
    previous.current.userUid!==input.payload?.userUid)
    throw new Error('staff_identity_immutable');
  if(input.mode==='retire'&&!previous?.current?.active)throw new Error('nothing_to_retire');
  const payload=input.mode==='upsert'?validatePayload(input.type,input.payload):null;
  if(input.mode==='retire'&&!text(input.reason,1000,10))throw new Error('retirement_reason_required');
  return {schemaVersion:1,institutionId:input.institutionId,
    departmentId:input.departmentId,recordId:input.recordId,type:input.type,
    revision:rev+1,workflowStatus:'draft',pending:{mode:input.mode,payload,
      reason:input.mode==='retire'?input.reason.trim():null},
    current:previous?.current||null,lastEditorUid:actor,
    lastReviewerUid:previous?.lastReviewerUid||null};
}
function planDecision(auth,input,previous){
  if(!previous||!input||Object.keys(input).some(k=>!['action','expectedRevision'].includes(k))||
      !['submit','approve','reject'].includes(input.action)||
      !integer(input.expectedRevision,0,1000000))throw new Error('invalid_decision');
  if(input.expectedRevision!==previous.revision)throw new Error('revision_conflict');
  const actor=assertActor(auth,previous.institutionId,input.action==='submit'?'edit':'admin');
  if(input.action==='submit'&&previous.workflowStatus!=='draft'||
      input.action!=='submit'&&previous.workflowStatus!=='submitted')throw new Error('invalid_transition');
  if(input.action==='submit'&&actor!==previous.lastEditorUid)throw new Error('permission_denied');
  if(input.action!=='submit'&&actor===previous.lastEditorUid)
    throw new Error('separation_of_duties');
  const revision=previous.revision+1;
  if(input.action==='submit')return {...previous,revision,workflowStatus:'submitted'};
  if(input.action==='reject')return {...previous,revision,workflowStatus:'draft',lastReviewerUid:actor};
  const current=previous.pending.mode==='retire'
    ?{...previous.current,active:false,retiredBy:actor,approvedRevision:revision}
    :{...previous.pending.payload,active:true,approvedBy:actor,approvedRevision:revision};
  return {...previous,revision,workflowStatus:current.active?'approved':'retired',
    current,pending:null,lastReviewerUid:actor};
}
function stableValue(value){
  if(Array.isArray(value))return value.map(stableValue);
  if(value&&typeof value==='object')return Object.fromEntries(Object.keys(value)
    .filter(key=>value[key]!==undefined).sort().map(key=>[key,stableValue(value[key])]));
  return value;
}
function digestState(row){
  const {updatedAt,...state}=row;
  return createHash('sha256').update(JSON.stringify(stableValue(state))).digest('hex');
}
function auditMatches(row,event){
  return !!row&&!!event&&event.recordId===row.recordId&&
    event.institutionId===row.institutionId&&event.departmentId===row.departmentId&&
    event.revision===row.revision&&event.digest===digestState(row);
}
function auditEvent(action,actor,before,after,at){
  return {schemaVersion:1,institutionId:after.institutionId,departmentId:after.departmentId,
    recordId:after.recordId,revision:after.revision,previousRevision:before?.revision||0,
    action,actorUid:actor,previousStatus:before?.workflowStatus||null,
    newStatus:after.workflowStatus,digest:digestState(after),
    approvedSnapshot:action==='approve'?after.current:null,at};
}
function enrollmentKey(departmentId,cohortId,studentUid){
  return createHash('sha256').update(`${departmentId}\u0000${cohortId}\u0000${studentUid}`).digest('hex');
}
function validPeriod(term,date){return !!term&&term.active!==false&&
  inDateRange(date,term.startDate,term.endDate);}
function calendar({from,to,terms,holidays,sessions,exceptions}){
  if(!validDate(from)||!validDate(to)||from>to||
    (Date.parse(`${to}T00:00:00Z`)-Date.parse(`${from}T00:00:00Z`))/86400000>31)
    throw new Error('invalid_calendar_range');
  const termById=new Map(terms.map(t=>[t.recordId,t]));
  const holidayDates=new Set(holidays.map(h=>`${h.termId}:${h.date}`));
  const overrides=new Map(exceptions.map(e=>[`${e.sessionId}:${e.date}`,e]));
  const result=[];
  for(let t=Date.parse(`${from}T00:00:00Z`);t<=Date.parse(`${to}T00:00:00Z`);t+=86400000){
    const date=new Date(t).toISOString().slice(0,10),weekday=dayOfWeek(date);
    for(const session of sessions){
      const term=termById.get(session.termId);
      if(!validPeriod(term,date)||session.weekday!==weekday)continue;
      const override=overrides.get(`${session.recordId}:${date}`);
      const isHoliday=holidayDates.has(`${session.termId}:${date}`);
      if(isHoliday||override?.action==='cancel'||
        override?.action==='move'&&override.newDate&&override.newDate!==date)continue;
      result.push({date,sessionId:session.recordId,termId:session.termId,
        cohortId:session.cohortId,staffId:session.staffId,
        resourceId:override?.resourceId||session.resourceId,
        startMinute:override?.action==='move'?override.startMinute:session.startMinute,
        endMinute:override?.action==='move'?override.endMinute:session.endMinute,
        rescheduled:override?.action==='move'});
    }
  }
  // A moved lesson may originate before the requested window and land inside it.
  for(const override of exceptions.filter(e=>e.action==='move'&&e.newDate&&e.newDate!==e.date)){
    if(!inDateRange(override.newDate,from,to))continue;
    const session=sessions.find(s=>s.recordId===override.sessionId);
    if(!session||session.weekday!==dayOfWeek(override.date))continue;
    const term=termById.get(session.termId);
    if(!validPeriod(term,override.date)||!validPeriod(term,override.newDate)||
      holidayDates.has(`${session.termId}:${override.newDate}`))continue;
    result.push({date:override.newDate,originalDate:override.date,
      sessionId:session.recordId,termId:session.termId,cohortId:session.cohortId,
      staffId:session.staffId,resourceId:override.resourceId||session.resourceId,
      startMinute:override.startMinute,endMinute:override.endMinute,rescheduled:true});
  }
  result.sort((a,b)=>a.date.localeCompare(b.date)||a.startMinute-b.startMinute);
  return result;
}
function assertNoScheduleConflict(entries){
  for(let i=0;i<entries.length;i++)for(let j=i+1;j<entries.length;j++){
    const a=entries[i],b=entries[j];
    if(a.date!==b.date||a.startMinute>=b.endMinute||b.startMinute>=a.endMinute)continue;
    if(a.staffId===b.staffId||a.resourceId===b.resourceId||a.cohortId===b.cohortId)
      throw new Error('schedule_conflict');
  }
}
module.exports={TYPES,RIGHTS,assertId,assertInstitution,assertUid,assertActor,
  assertAccess,validateGrant,assertIdentity,validatePayload,planSave,planDecision,
  auditEvent,validDate,dayOfWeek,inDateRange,timeRange,enrollmentKey,calendar,
  assertNoScheduleConflict,digestState,auditMatches};
