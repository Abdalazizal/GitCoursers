'use strict';
const {txAll}=require('./tx_all.cjs');
/** Verified, READ-ONLY seven-day academic calendar and own attendance snapshot.
 * All sources are internally approved; neither SIS data nor exam eligibility.
 * A missing/unaudited dependency fails closed. */
const D=require('./academy_department_enterprise_logic.cjs');
const A=require('./academy_attendance_logic.cjs');
const {verifyCourseEnrollment}=require('./academy_internal_course_link.cjs');

function weekEnd(fromDate){
  if(!D.validDate(fromDate))throw new Error('invalid_calendar_date');
  const epoch=Date.parse(`${fromDate}T00:00:00Z`);
  if(epoch>Date.parse('9999-12-24T00:00:00Z'))throw new Error('invalid_calendar_range');
  return new Date(epoch+6*86400000).toISOString().slice(0,10);
}
async function fetchType(tx,root,departmentId,type){
  const snap=await tx.get(root.collection('academy_department_records')
    .where('departmentId','==',departmentId).where('type','==',type).limit(151));
  if(snap.size>150)throw new Error('department_calendar_limit');
  return snap.docs.map(doc=>{
    const row=doc.data();
    if(row.recordId!==doc.id||row.departmentId!==departmentId||row.type!==type)
      throw new Error('department_calendar_integrity_failed');
    return row;
  });
}
async function auditOne(tx,root,record,institutionId,departmentId){
  if(record.institutionId!==institutionId||record.departmentId!==departmentId||
      record.current?.active!==true||!Number.isSafeInteger(record.revision)||
      record.revision<1)throw new Error('department_calendar_integrity_failed');
  const snap=await tx.get(root.collection('academy_department_audit')
    .doc(`${record.recordId}_r${record.revision}`));
  if(!snap.exists||!D.auditMatches(record,snap.data()))
    throw new Error('department_calendar_audit_failed');
  return {...record.current,recordId:record.recordId,type:record.type};
}
function attendanceResult(row,event,uid){
  if(!row)return {state:'unrecorded'};
  const occurrence=row.current?.occurrence;
  const keys=['date','sessionId','cohortId','termId','staffId',
    'resourceId','startMinute','endMinute'];
  if(row.workflowStatus==='revoked'||row.current?.active!==true)
    return {state:'not_approved'};
  if(!['approved','draft','submitted'].includes(row.workflowStatus))
    return {state:'not_approved'};
  if(row.date!==event.date||!keys.every(key=>occurrence?.[key]===event[key]))
    return {state:'schedule_changed'};
  if(!Array.isArray(row.current.entries))throw new Error('attendance_entries_integrity_failed');
  const entries=row.current.entries.filter(entry=>entry.studentUid===uid);
  if(entries.length>1)throw new Error('attendance_entries_integrity_failed');
  if(entries.length===0)return {state:'not_in_approved_roster'};
  if(!['present','late','absent','excused'].includes(entries[0].status))
    throw new Error('attendance_entries_integrity_failed');
  return {state:row.workflowStatus==='approved'?'approved':'approved_pending_amendment',
    studentStatus:entries[0].status};
}
async function cohortWeek({tx,p,auth,role,input,getUser,registrationContext}){
  const endDate=weekEnd(input.fromDate);
  const context=await registrationContext({tx,p,auth,role,input,getUser});
  const {departmentId,disciplineId,trackId,uid}=context;
  const proof=await verifyCourseEnrollment({tx,root:p.root,auth,
    institutionId:p.root.id,courseContext:{departmentId,
      cohortId:input.cohortId,trackId},disciplineId,studentUid:uid,
    right:role==='admin'?'approve':'self'});
  const operations=p.root.collection('academy_department_records');
  const [enrollmentSnap,cohortSnap]=await txAll([
    tx.get(operations.doc(proof.enrollmentRecordId)),tx.get(operations.doc(input.cohortId)),
  ]);
  const enrollment=enrollmentSnap.data(),cohort=cohortSnap.data();
  if(!enrollment||!cohort||enrollment.current?.active!==true||
      cohort.current?.active!==true||cohort.current.trackId!==trackId||
      enrollment.current.studentUid!==uid)throw new Error('active_course_enrollment_required');
  const termId=D.assertId(cohort.current.termId);
  const termSnap=await tx.get(operations.doc(termId));
  const term=termSnap.data();
  if(!term||term.type!=='term'||term.departmentId!==departmentId)
    throw new Error('course_term_or_enrollment_invalid');
  await auditOne(tx,p.root,term,p.root.id,departmentId);
  const [sessions,holidays,exceptions]=await txAll([
    fetchType(tx,p.root,departmentId,'session'),
    fetchType(tx,p.root,departmentId,'holiday'),
    fetchType(tx,p.root,departmentId,'exception'),
  ]);
  const selectedSessions=sessions.filter(row=>row.current?.active===true&&
    row.current.cohortId===input.cohortId&&row.current.termId===termId);
  if(selectedSessions.length>60)throw new Error('cohort_schedule_limit');
  const sessionIds=new Set(selectedSessions.map(row=>row.recordId));
  // An audited session must still reference a live, audited staff member and
  // resource. A retired classroom/teacher cannot silently remain on a new
  // timetable. Deduplicate references to bound network cost.
  const dependencies=new Map();
  for(const session of selectedSessions){
    const staffId=D.assertId(session.current.staffId);
    const resourceId=D.assertId(session.current.resourceId);
    dependencies.set(staffId,'staff');
    if(dependencies.has(resourceId)&&dependencies.get(resourceId)!=='resource')
      throw new Error('invalid_session_dependencies');
    dependencies.set(resourceId,'resource');
  }
  if(dependencies.size>100)throw new Error('cohort_schedule_limit');
  await txAll([...dependencies].map(async ([id,type])=>{
    const snap=await tx.get(operations.doc(id));
    const row=snap.exists?snap.data():null;
    if(!row||row.recordId!==id||row.type!==type)
      throw new Error('invalid_session_dependencies');
    await auditOne(tx,p.root,row,p.root.id,departmentId);
  }));
  const selectedHolidays=holidays.filter(row=>row.current?.active===true&&
    row.current.termId===termId);
  const selectedExceptions=exceptions.filter(row=>row.current?.active===true&&
    sessionIds.has(row.current.sessionId));
  const records=[...selectedSessions,...selectedHolidays,...selectedExceptions];
  const approved=await txAll(records.map(row=>
    auditOne(tx,p.root,row,p.root.id,departmentId)));
  const byType=type=>approved.filter(row=>row.type===type);
  const events=D.calendar({from:input.fromDate,to:endDate,
    terms:[{...term.current,recordId:termId}],holidays:byType('holiday'),
    sessions:byType('session'),exceptions:byType('exception')});
  D.assertNoScheduleConflict(events);
  if(events.length>60)throw new Error('cohort_schedule_limit');
  const enrolledOn=enrollment.current.enrolledOn;
  const selected=events.filter(event=>event.cohortId===input.cohortId&&
    event.date>=enrolledOn&&(event.originalDate||event.date)>=enrolledOn);
  const titleMap=new Map(selectedSessions.map(row=>[row.recordId,row.current.title]));
  const items=[];
  for(const event of selected){
    const attendanceId=A.attendanceId(departmentId,event.sessionId,
      event.originalDate||event.date);
    const attendanceSnap=await tx.get(p.root.collection('academy_department_attendance')
      .doc(attendanceId));
    const row=attendanceSnap.exists?attendanceSnap.data():null;
    if(row){
      if(row.recordId!==attendanceId||row.institutionId!==p.root.id||
          row.departmentId!==departmentId||row.sessionId!==event.sessionId||
          !Number.isSafeInteger(row.revision)||row.revision<1)
        throw new Error('attendance_scope_mismatch');
      const auditSnap=await tx.get(p.root.collection('academy_department_attendance_audit')
        .doc(`${attendanceId}_r${row.revision}`));
      if(!auditSnap.exists||!D.auditMatches(row,auditSnap.data()))
        throw new Error('attendance_audit_integrity_failed');
    }
    items.push({date:event.date,sessionId:event.sessionId,
      title:titleMap.get(event.sessionId)||'حصة تعليمية',
      startMinute:event.startMinute,endMinute:event.endMinute,
      rescheduled:event.rescheduled===true,
      attendance:attendanceResult(row,event,uid)});
  }
  return {fromDate:input.fromDate,toDate:endDate,
    cohortId:input.cohortId,cohortTitle:cohort.current.title,
    timeZone:term.current.timeZone||'UTC',items,
    enrollmentRevision:proof.enrollmentRevision,
    scope:'approved_internal_cohort_timetable_and_own_attendance_only',
    readOnly:true};
}
module.exports={weekEnd,attendanceResult,cohortWeek};
