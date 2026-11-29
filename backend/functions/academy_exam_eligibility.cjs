'use strict';
const {txAll}=require('./tx_all.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const A=require('./academy_attendance_logic.cjs');
const attendance=require('./academy_attendance_transaction.cjs');
const {verifyExamAudit}=require('./academy_examination_logic.cjs');
const {verifyCourseEnrollment}=require('./academy_internal_course_link.cjs');
const {publishedParent}=require('./academy_internal_results_transaction.cjs');

async function readExam({tx,root,examId,institutionId}){
 D.assertId(examId);D.assertInstitution(institutionId);
 const snap=await tx.get(root.collection('academy_examinations').doc(examId));
 if(!snap.exists)throw new Error('not_found');
 const exam=snap.data();
 if(exam.institutionId!==institutionId||exam.examId!==examId||root.id!==institutionId)
  throw new Error('permission_denied');
 if(exam.status!=='approved')throw new Error('exam_not_approved');
 await verifyExamAudit(tx,root,exam);
 return exam;
}
async function assertExamStaff({tx,root,auth,exam,right}){
 if(!['view','edit','approve'].includes(right)||root.id!==exam.institutionId)
  throw new Error('permission_denied');
 D.assertActor(auth,exam.institutionId,right==='approve'?'admin':undefined);
 const catalog=root.collection('academy_catalog').doc(D.assertId(exam.departmentId));
 await T.publishedDepartment(tx,catalog,exam.institutionId,exam.departmentId);
 await T.accessFor(tx,{catalog,access:root.collection('academy_department_access')},auth,right);
}
function wallTime(instant,formatter){
 const date=new Date(instant);
 const parts=Object.fromEntries(formatter.formatToParts(date).map(({type,value})=>[type,value]));
 return {date:`${parts.year}-${parts.month}-${parts.day}`,
  millisecond:(Number(parts.hour)*3600+Number(parts.minute)*60+Number(parts.second))*1000+date.getUTCMilliseconds()};
}
function examWindow(exam,timeZone){
 // Exams use UTC instants. Attendance uses the approved term's civil date
 // and local minute. Treat the end as exclusive, including midnight.
 if(typeof timeZone!=='string'||!timeZone)throw new Error('exam_term_timezone_required');
 const formatter=new Intl.DateTimeFormat('en-CA',{timeZone,year:'numeric',month:'2-digit',
  day:'2-digit',hour:'2-digit',hourCycle:'h23',minute:'2-digit',second:'2-digit'});
 const start=Date.parse(exam.startAt),end=Date.parse(exam.endAt);
 if(!Number.isFinite(start)||!Number.isFinite(end)||end<=start)
  throw new Error('invalid_exam_window');
 const first=wallTime(start,formatter),last=wallTime(end-1,formatter);
 if(first.date!==last.date||last.millisecond-first.millisecond!==end-start-1)
  throw new Error('exam_outside_single_attendance_window');
 return {date:first.date,startMinute:Math.floor(first.millisecond/60000),
  endMinute:Math.ceil((last.millisecond+1)/60000)};
}
function activeRecord(rows,id,type){
 const row=rows.find(r=>r.recordId===id&&r.type===type&&r.current?.active===true);
 if(!row)throw new Error('missing_approved_'+type);
 return row;
}
async function academicContext(tx,root,exam){
 const records=root.collection('academy_department_records');
 const get=async (recordId,type)=>{
  const snap=await tx.get(records.doc(D.assertId(recordId)));
  const row=snap.exists?snap.data():null;
  if(!row||row.recordId!==recordId||row.institutionId!==exam.institutionId||
    row.departmentId!==exam.departmentId||row.type!==type||row.current?.active!==true)
   throw new Error('missing_approved_'+type);
  return row;
 };
 const cohort=await get(exam.cohortId,'cohort');
 const term=await get(cohort.current.termId,'term');
 const disciplineId=D.assertId(cohort.current.specializationId);
 const window=examWindow(exam,term.current.timeZone);
 if(cohort.current.trackId!==exam.courseId||
   !D.inDateRange(window.date,term.current.startDate,term.current.endDate))
  throw new Error('exam_course_or_term_mismatch');
 await publishedParent(tx,root,exam.institutionId,disciplineId);
 return {term,disciplineId,window};
}
function requireExamStudent(root,exam,auth,studentUid){
 if(root.id!==exam.institutionId||exam.status!=='approved'||
   auth?.uid!==studentUid||auth.token?.role!=='student'||auth.token.email_verified!==true||
   auth.token.institutionId!==exam.institutionId)throw new Error('permission_denied');
}
async function registration({tx,root,auth,exam,studentUid,right,disciplineId,date}){
 const courseContext={departmentId:exam.departmentId,cohortId:exam.cohortId,trackId:exam.courseId};
 const courseVerification=await verifyCourseEnrollment({tx,root,auth,
  institutionId:exam.institutionId,courseContext,studentUid,disciplineId,
  right:right||'self',examDate:date});
 return {disciplineId,courseVerification};
}
async function verifyStudentRegistration({tx,root,auth,exam,studentUid}){
 D.assertUid(studentUid);
 requireExamStudent(root,exam,auth,studentUid);
 const {disciplineId,window}=await academicContext(tx,root,exam);
 return registration({tx,root,auth,exam,studentUid,disciplineId,date:window.date});
}
function liveCalendar(rows,from,to){
 const active=rows.filter(row=>row.current?.active===true)
  .map(row=>({...row.current,recordId:row.recordId,type:row.type}));
 const events=D.calendar({from,to,
  terms:active.filter(r=>r.type==='term'),sessions:active.filter(r=>r.type==='session'),
  exceptions:active.filter(r=>r.type==='exception'),holidays:active.filter(r=>r.type==='holiday')});
 D.assertNoScheduleConflict(events);
 return events;
}
async function resolveExamOccurrence(tx,root,exam){
 const catalog=root.collection('academy_catalog').doc(exam.departmentId);
 const p={root,catalog,records:root.collection('academy_department_records'),
  audit:root.collection('academy_department_audit')};
 const rows=await T.departmentRows(tx,p);
 if(rows.some(r=>r.institutionId!==exam.institutionId||r.departmentId!==exam.departmentId))
  throw new Error('department_data_scope_mismatch');
 const {term,disciplineId,window}=await academicContext(tx,root,exam);
 const cohort=activeRecord(rows,exam.cohortId,'cohort');
 const events=liveCalendar(rows,window.date,window.date);
 const matches=events.filter(event=>event.cohortId===exam.cohortId&&
  event.termId===term.recordId&&event.resourceId===exam.resourceId&&
  event.startMinute<=window.startMinute&&event.endMinute>=window.endMinute);
 if(matches.length!==1)throw new Error('exam_attendance_occurrence_mismatch');
 const occurrence=matches[0];
 const session=activeRecord(rows,occurrence.sessionId,'session');
 if(session.current.trackId!=null&&session.current.trackId!==exam.courseId)
  throw new Error('exam_course_or_term_mismatch');
 const staff=activeRecord(rows,occurrence.staffId,'staff');
 const resource=activeRecord(rows,occurrence.resourceId,'resource');
 const exception=rows.filter(r=>r.type==='exception'&&r.current?.active===true&&
  r.current.sessionId===occurrence.sessionId&&r.current.date===(occurrence.originalDate||occurrence.date));
 await txAll([cohort,term,session,staff,resource,...exception].map(row=>T.assertLatestAudit(tx,p,row)));
 return {occurrence,window,disciplineId,cohort,resource,rows};
}
async function loadOccurrence(tx,root,exam){
 const {occurrence,window,disciplineId}=await resolveExamOccurrence(tx,root,exam);
 const id=A.attendanceId(exam.departmentId,occurrence.sessionId,occurrence.originalDate||occurrence.date);
 const refs=attendance.collections({root});
 const snap=await tx.get(refs.sheets.doc(id));
 const sheet=snap.exists?snap.data():null;
 if(!sheet||sheet.current?.active!==true||!['approved','draft','submitted'].includes(sheet.workflowStatus)||
   sheet.recordId!==id||sheet.institutionId!==exam.institutionId||sheet.departmentId!==exam.departmentId||
   sheet.date!==window.date||sheet.sessionId!==occurrence.sessionId)
  throw new Error('approved_exam_attendance_required');
 await attendance.assertSheetAudit(tx,refs,sheet);
 const recorded=sheet.current.occurrence;
 if(!recorded||['date','originalDate','termId','sessionId','cohortId','resourceId','staffId',
   'startMinute','endMinute','rescheduled'].some(k=>recorded[k]!==occurrence[k]))
  throw new Error('exam_attendance_schedule_changed');
 return {id,date:window.date,disciplineId,entries:A.entriesOf(sheet.current.entries)};
}
// Exam objects are fresh snapshots returned by readExam for each transaction
// attempt. Bind reuse to that object and the transaction (never to an exam ID).
const occurrences=new WeakMap();
async function assertEligible({tx,root,auth,exam,studentUid,attendanceId,right}){
 D.assertUid(studentUid);
 if(root.id!==exam.institutionId||exam.status!=='approved')throw new Error('exam_not_approved');
 if(right==null){
  requireExamStudent(root,exam,auth,studentUid);
 }else{
  if(!['edit','approve'].includes(right))throw new Error('permission_denied');
  await assertExamStaff({tx,root,auth,exam,right});
 }
 let shared=occurrences.get(exam);
 if(!shared||shared.tx!==tx){
  shared={tx,value:loadOccurrence(tx,root,exam)};
  occurrences.set(exam,shared);
 }
 const occurrence=await shared.value;
 if(attendanceId!=null&&attendanceId!==occurrence.id)
  throw new Error('exam_attendance_occurrence_mismatch');
 const studentEntry=occurrence.entries.find(row=>row.studentUid===studentUid);
 if(!studentEntry||!['present','late'].includes(studentEntry.status))
  throw new Error('exam_presence_required');
 const evidence=await registration({tx,root,auth,exam,studentUid,right,
  disciplineId:occurrence.disciplineId,date:occurrence.date});
 return {...evidence,attendanceId:occurrence.id};
}
module.exports={readExam,assertExamStaff,verifyStudentRegistration,assertEligible,examWindow,resolveExamOccurrence,liveCalendar,wallTime};
