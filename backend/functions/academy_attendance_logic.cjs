'use strict';
/** Internal classroom attendance evidence; never an official grade or SIS attestation. */
const {createHash}=require('node:crypto');
const D=require('./academy_department_enterprise_logic.cjs');
const STATUS=new Set(['present','late','absent','excused']);
const sha=value=>createHash('sha256').update(value).digest('hex');
function attendanceId(departmentId,sessionId,originalDate){
  D.assertId(departmentId);D.assertId(sessionId);
  if(!D.validDate(originalDate))throw new Error('invalid_calendar_date');
  return `att_${sha(`${departmentId}\u0000${sessionId}\u0000${originalDate}`).slice(0,48)}`;
}
function assertExact(value,keys,error='invalid_attendance_request'){
  if(!value||typeof value!=='object'||Array.isArray(value)||
    Object.keys(value).some(k=>!keys.includes(k)))throw new Error(error);
}
function revision(value){if(!Number.isSafeInteger(value)||value<0||value>1000000)
  throw new Error('invalid_revision');return value;}
function entriesOf(value){
  if(!Array.isArray(value)||value.length<1||value.length>50)
    throw new Error('invalid_attendance_entries');
  const seen=new Set();
  const entries=value.map(row=>{
    assertExact(row,['studentUid','status'],'invalid_attendance_entries');
    D.assertUid(row.studentUid);
    if(!STATUS.has(row.status)||seen.has(row.studentUid))
      throw new Error('invalid_attendance_entries');
    seen.add(row.studentUid);
    return {studentUid:row.studentUid,status:row.status};
  });
  return entries.sort((a,b)=>a.studentUid.localeCompare(b.studentUid));
}
function savePlan(auth,input,before){
  assertExact(input,['institutionId','departmentId','sessionId','date','recordId',
    'mode','entries','reason','evidenceReference','expectedRevision']);
  const uid=D.assertActor(auth,input.institutionId);
  D.assertId(input.departmentId);D.assertId(input.sessionId);
  if(input.recordId!=null)D.assertId(input.recordId);
  if(!D.validDate(input.date)||!['record','correct','revoke'].includes(input.mode))
    throw new Error('invalid_attendance_request');
  revision(input.expectedRevision);
  if((before?.revision||0)!==input.expectedRevision)throw new Error('revision_conflict');
  if(before&&(before.institutionId!==input.institutionId||
    before.departmentId!==input.departmentId||before.sessionId!==input.sessionId||
    before.date!==input.date))throw new Error('immutable_identity');
  if(before?.workflowStatus==='submitted')throw new Error('under_review');
  if(before?.workflowStatus==='revoked')throw new Error('revoked_record_final');
  if(before?.current?.active&&input.mode==='record')throw new Error('correction_required');
  if(!before?.current?.active&&input.mode!=='record')throw new Error('no_approved_attendance');
  if(input.mode!=='record'&&(!D.validDate(input.date)||
    typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>1000))
    throw new Error('attendance_reason_required');
  if(input.mode==='record'&&input.reason!=null&&
    (typeof input.reason!=='string'||input.reason.length>1000))
    throw new Error('invalid_attendance_request');
  const evidence=input.evidenceReference;
  if(input.mode!=='revoke'&&(typeof evidence!=='string'||
    evidence.trim().length<8||evidence.length>240))
    throw new Error('invalid_attendance_evidence');
  if(input.mode==='revoke'&&input.entries!=null)throw new Error('invalid_attendance_request');
  const entries=input.mode==='revoke'?null:entriesOf(input.entries);
  return {schemaVersion:1,institutionId:input.institutionId,
    departmentId:input.departmentId,sessionId:input.sessionId,date:input.date,
    recordId:before?.recordId||null,revision:(before?.revision||0)+1,
    workflowStatus:'draft',pending:{mode:input.mode,entries,
      evidenceReference:input.mode==='revoke'?null:evidence.trim(),
      reason:input.reason?.trim()||null},current:before?.current||null,
    lastEditorUid:uid,lastEditorRole:auth.token.role,
    lastReviewerUid:before?.lastReviewerUid||null};
}
function decisionPlan(auth,input,before,context){
  assertExact(input,['institutionId','departmentId','recordId','action','expectedRevision']);
  if(!before)throw new Error('not_found');
  D.assertId(input.departmentId);D.assertId(input.recordId);
  revision(input.expectedRevision);
  if(input.expectedRevision!==before.revision)throw new Error('revision_conflict');
  if(before.institutionId!==input.institutionId||before.departmentId!==input.departmentId||
    before.recordId!==input.recordId)throw new Error('immutable_identity');
  if(!['submit','approve','reject'].includes(input.action))throw new Error('invalid_decision');
  const uid=D.assertActor(auth,input.institutionId,input.action==='submit'?undefined:'admin');
  if(input.action==='submit'&&before.workflowStatus!=='draft'||
    input.action!=='submit'&&before.workflowStatus!=='submitted')
    throw new Error('invalid_transition');
  if(input.action==='submit'&&uid!==before.lastEditorUid)throw new Error('permission_denied');
  if(input.action!=='submit'&&uid===before.lastEditorUid)
    throw new Error('separation_of_duties');
  const next={...before,revision:before.revision+1};
  if(input.action==='submit')return {...next,workflowStatus:'submitted'};
  if(input.action==='reject')return {...next,workflowStatus:'draft',lastReviewerUid:uid};
  if(before.pending?.mode==='revoke')return {...next,workflowStatus:'revoked',pending:null,
    lastReviewerUid:uid,current:{...before.current,active:false,
      revokedBy:uid,revokedRevision:next.revision}};
  if(!context?.occurrence||!context?.rosterDigest)
    throw new Error('unverified_attendance_context');
  return {...next,workflowStatus:'approved',pending:null,lastReviewerUid:uid,
    current:{active:true,mode:before.pending.mode,entries:before.pending.entries,
      evidenceReference:before.pending.evidenceReference,
      reason:before.pending.reason,occurrence:context.occurrence,
      rosterDigest:context.rosterDigest,approvedBy:uid,
      approvedRevision:next.revision}};
}
function attendanceAudit(action,uid,before,next,at){
  const event={schemaVersion:1,institutionId:next.institutionId,
    departmentId:next.departmentId,recordId:next.recordId,
    revision:next.revision,previousRevision:before?.revision||0,action,
    actorUid:uid,previousStatus:before?.workflowStatus||null,
    newStatus:next.workflowStatus,digest:D.digestState(next),
    approvedSnapshot:action==='approve'?next.current:null,at};
  return event;
}
function approvedMetrics(rows,{minimumStudents=5}={}){
  const grouped=new Map();let excluded=0;
  for(const row of rows){
    // The last approved snapshot remains authoritative while a correction is
    // drafted/reviewed; a pending change cannot erase published attendance.
    if(!['approved','draft','submitted'].includes(row.workflowStatus)||
      row.current?.active!==true){excluded++;continue;}
    const key=row.current.occurrence?.cohortId;
    if(typeof key!=='string'||!Array.isArray(row.current.entries)){excluded++;continue;}
    const g=grouped.get(key)||{cohortId:key,classes:0,students:new Set(),
      present:0,late:0,absent:0,excused:0};
    g.classes++;
    for(const e of row.current.entries){
      if(!STATUS.has(e.status)){excluded++;continue;}
      g.students.add(e.studentUid);g[e.status]++;
    }
    grouped.set(key,g);
  }
  return {scope:'internally_approved_attendance_only_not_official_assessment',
    excludedCount:excluded,
    cohorts:[...grouped.values()].sort((a,b)=>a.cohortId.localeCompare(b.cohortId)).map(g=>{
      if(g.students.size<minimumStudents)return {cohortId:g.cohortId,status:'suppressed'};
      const denominator=g.present+g.late+g.absent+g.excused;
      const attendanceRate=denominator?Math.round(10000*(g.present+g.late)/denominator)/100:0;
      return {cohortId:g.cohortId,status:'available',classes:g.classes,
        uniqueStudents:g.students.size,present:g.present,late:g.late,
        absent:g.absent,excused:g.excused,attendanceRate,
        alert:g.classes>=3&&attendanceRate<75?'low_attendance':'none'};
    })};
}
function coverageReport(events,sheets){
  const lookup=new Map(sheets.map(r=>[r.recordId,r]));
  const output=events.map(e=>{
    const id=attendanceId(e.departmentId,e.sessionId,e.originalDate||e.date);
    const row=lookup.get(id);
    const current=row?.current;
    const matchSchedule=['date','sessionId','cohortId','termId','staffId',
      'resourceId','startMinute','endMinute'].every(k=>
      current?.occurrence?.[k]===e[k]);
    const state=!row?'missing':row.workflowStatus==='revoked'?'revoked':
      row.date!==e.date?'rescheduled_after_record':
      current?.active===true&&!matchSchedule?'schedule_changed_after_approval':
      current?.active===true&&row.workflowStatus==='approved'?'approved':
      current?.active===true&&['draft','submitted'].includes(row.workflowStatus)
        ?'approved_pending_amendment':
      'awaiting_approval';
    return {sessionId:e.sessionId,cohortId:e.cohortId,date:e.date,
      originalDate:e.originalDate||e.date,state};
  });
  const totals={scheduled:output.length,approved:0,missing:0,
    approvedPendingAmendment:0,awaitingApproval:0,revoked:0,
    rescheduledAfterRecord:0,scheduleChangedAfterApproval:0};
  for(const row of output){
    const key={approved:'approved',missing:'missing',revoked:'revoked',
      approved_pending_amendment:'approvedPendingAmendment',
      awaiting_approval:'awaitingApproval',rescheduled_after_record:'rescheduledAfterRecord',
      schedule_changed_after_approval:'scheduleChangedAfterApproval'}[row.state];
    totals[key]++;
  }
  return {scope:'internal_classroom_coverage_only_not_assessment',totals,events:output};
}
module.exports={attendanceId,assertExact,revision,entriesOf,savePlan,
  decisionPlan,attendanceAudit,approvedMetrics,coverageReport,sha};
