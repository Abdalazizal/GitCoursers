'use strict';
/** V6.41.2 attendance command center. Page metrics are deliberately NOT global
 * and must never be interpreted as a certified student assessment or SIS record.
 */
const A=require('./academy_attendance_logic.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const PAGE_MIN=5,PAGE_MAX=50,MAX_DAYS=93,MIN_COHORT=5;
function request(input){
  A.assertExact(input,['institutionId','departmentId','from','to','cohortId',
    'sessionId','cursor','pageSize','format']);
  D.assertId(input.departmentId);
  if(!D.validDate(input.from)||!D.validDate(input.to))throw Error('attendance_invalid_period');
  const from=Date.parse(input.from+'T00:00:00Z'),to=Date.parse(input.to+'T00:00:00Z');
  if(to<from||to-from>=MAX_DAYS*86400000)throw Error('attendance_period_limit');
  if(input.cohortId!=null)D.assertId(input.cohortId);
  if(input.sessionId!=null)D.assertId(input.sessionId);
  if(input.cursor!=null)D.assertId(input.cursor);
  const pageSize=input.pageSize??30;
  if(!Number.isInteger(pageSize)||pageSize<PAGE_MIN||pageSize>PAGE_MAX)
    throw Error('attendance_page_size_limit');
  const format=input.format??'summary';
  if(!['summary','csv'].includes(format))throw Error('attendance_invalid_export');
  return {...input,pageSize,format};
}
function verified(row,inst,dept,docId){
  if(!row||row.recordId!==docId||row.institutionId!==inst||
    row.departmentId!==dept||typeof row.date!=='string'||
    !D.validDate(row.date)||!Number.isInteger(row.revision)||row.revision<1||
    !['approved','draft','submitted','revoked'].includes(row.workflowStatus)||
    (row.workflowStatus==='revoked'&&row.current?.active===true)||
    row.current?.active===true&&(!Array.isArray(row.current.entries)||
      typeof row.current.occurrence?.cohortId!=='string'||
      row.current.entries.length<1||row.current.entries.length>50))
    throw Error('attendance_insights_integrity_failed');
  if(row.current?.active){
    const uids=new Set();
    for(const e of row.current.entries){
      if(!e||typeof e.studentUid!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(e.studentUid)||
        !['present','late','absent','excused'].includes(e.status)||uids.has(e.studentUid))
        throw Error('attendance_insights_integrity_failed');
      uids.add(e.studentUid);
    }
  }
  return row;
}
function rowsForPage(rows,filters){
  return rows.filter(row=>row.date>=filters.from&&row.date<=filters.to&&
    (filters.sessionId==null||row.sessionId===filters.sessionId)&&
    (filters.cohortId==null||row.current?.occurrence?.cohortId===filters.cohortId));
}
function calc(rows,{minimumStudents=MIN_COHORT}={}){
  const cohorts=new Map(),daily=new Map(),sessions=new Map();
  const states={approved:0,approvedPendingReview:0,awaitingApproval:0,revoked:0};
  let counted=0,excluded=0;
  for(const row of rows){
    const active=row.current?.active===true;
    if(!active){
      if(row.workflowStatus==='revoked')states.revoked++;
      else states.awaitingApproval++;
      excluded++;continue;
    }
    if(!['approved','draft','submitted'].includes(row.workflowStatus)){
      excluded++;continue;
    }
    if(row.workflowStatus==='approved')states.approved++;
    else states.approvedPendingReview++;
    counted++;
    const cohortId=row.current.occurrence.cohortId;
    const group=cohorts.get(cohortId)||{cohortId,classes:0,students:new Map(),
      present:0,late:0,absent:0,excused:0};
    group.classes++;
    const day=daily.get(row.date)||{date:row.date,classes:0,present:0,late:0,
      absent:0,excused:0};day.classes++;
    const sessionKey=`${cohortId}|${row.sessionId}`;
    const session=sessions.get(sessionKey)||{cohortId,sessionId:row.sessionId,
      classes:0,present:0,late:0,absent:0,excused:0};session.classes++;
    for(const e of row.current.entries){
      group[e.status]++;day[e.status]++;session[e.status]++;
      const current=group.students.get(e.studentUid)||{studentUid:e.studentUid,
        present:0,late:0,absent:0,excused:0,classes:0};
      current[e.status]++;current.classes++;
      group.students.set(e.studentUid,current);
    }
    cohorts.set(cohortId,group);daily.set(row.date,day);sessions.set(sessionKey,session);
  }
  const aggregate=g=>{
    const considered=g.present+g.late+g.absent;
    return {...g,attendanceRate:considered?
      Math.round((g.present+g.late)*10000/considered)/100:null,
      denominator:'recorded_present_late_absent_excludes_excused'};
  };
  const groups=[],atRisk=[];
  for(const g of [...cohorts.values()].sort((a,b)=>a.cohortId.localeCompare(b.cohortId))){
    if(g.students.size<minimumStudents){
      groups.push({cohortId:g.cohortId,status:'suppressed',
        reason:'fewer_than_five_distinct_students_in_this_page'});continue;
    }
    const {students,...published}=g;
    groups.push({...aggregate(published),status:'available',
      uniqueObservedStudents:students.size,
      observationScope:'distinct_students_in_approved_page_sheets_not_all_enrolled'});
    for(const member of students.values()){
      if(member.classes<3)continue;
      const rate=aggregate(member).attendanceRate;
      if(member.absent>=2||(rate!==null&&rate<75)){
        atRisk.push({cohortId:g.cohortId,studentUid:member.studentUid,
          classesObserved:member.classes,absences:member.absent,
          lateness:member.late,attendanceRate:rate,
          reason:'requires_manual_staff_followup_not_a_disciplinary_decision'});
      }
    }
  }
  atRisk.sort((a,b)=>b.absences-a.absences||a.studentUid.localeCompare(b.studentUid));
  const visibleIds=new Set(groups.filter(g=>g.status==='available').map(g=>g.cohortId));
  const suppressedPresent=groups.some(g=>g.status==='suppressed');
  return {scope:'audited_internal_attendance_page_not_sis_or_certified_grades',
    denominator:'observed_approved_entry_events_on_this_page',
    recordsMatched:rows.length,approvedSheetsCounted:counted,
    excludedSheets:excluded,states,
    cohorts:groups,
    daily:suppressedPresent?[]:[...daily.values()]
      .sort((a,b)=>a.date.localeCompare(b.date)).map(aggregate),
    dailyPrivacy:suppressedPresent?'suppressed_because_one_or_more_cohorts_have_fewer_than_five_observed_students':
      'available_for_this_page_only',
    sessions:[...sessions.values()].filter(x=>visibleIds.has(x.cohortId))
      .sort((a,b)=>a.cohortId.localeCompare(b.cohortId)||a.sessionId.localeCompare(b.sessionId))
      .map(aggregate),
    studentsRequiringReview:atRisk,
    privacy:'student_identifiers_admin_only_suppressed_for_small_observed_cohorts'};
}
const escapeCsv=require('./safe_csv.cjs').cell;
function csv(rows,meta){
  const lines=[['recordId','date','sessionId','cohortId','workflowStatus',
    'approvalState','present','late','absent','excused','revision']];
  for(const row of rows){
    const counts={present:0,late:0,absent:0,excused:0};
    const current=row.current?.active===true?row.current:null;
    for(const e of current?.entries||[])counts[e.status]++;
    lines.push([row.recordId,row.date,row.sessionId,current?.occurrence?.cohortId||'',
      row.workflowStatus,current?'approved_snapshot':'not_approved',
      counts.present,counts.late,counts.absent,counts.excused,row.revision]);
  }
  return '\ufeff'+[['# scope', 'PAGE_ONLY_NOT_INSTITUTION_COMPLETE'],
    ['# firstDocument',meta.firstId||''],['# lastDocument',meta.lastId||''],
    ['# nextCursor',meta.nextCursor||''],['# isCompleteForDepartment',meta.isComplete]]
    .concat(lines).map(line=>line.map(escapeCsv).join(',')).join('\r\n');
}
module.exports={PAGE_MIN,PAGE_MAX,MAX_DAYS,MIN_COHORT,request,verified,rowsForPage,calc,csv};
