'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const A=require('../functions/academy_attendance_logic.cjs');
const S=require('../functions/academy_attendance_transaction.cjs');
const inst='school_01',dept='dept_1',date='2026-11-17';
const teacher={uid:'teacher_1',token:{institutionId:inst,email_verified:true,role:'teacher'}};
const reviewer={uid:'admin_2',token:{institutionId:inst,email_verified:true,role:'admin'}};
const manager={uid:'admin_1',token:{institutionId:inst,email_verified:true,role:'admin'}};
const options={serverTimestamp:()=> 'SERVER_TIME',now:()=> '2026-11-20T08:00:00.000Z'};
class Ref {
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(n){return new Col(this.db,`${this.path}/${n}`);}
}
class Col {
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Ref(this.db,`${this.path}/${id}`);}
  where(f,o,v){assert.equal(o,'==');return new Query(this.db,this.path,f,v,Infinity);}
}
class Query {
  constructor(db,path,field,value,max){Object.assign(this,{db,path,field,value,max});}
  limit(n){return new Query(this.db,this.path,this.field,this.value,n);}
}
class FakeDB {
  constructor(){this.rows=new Map();}
  collection(n){return new Col(this,n);}
  put(path,data){this.rows.set(path,structuredClone(data));}
  read(path){const v=this.rows.get(path);return v==null?null:structuredClone(v);}
  get(ref){return {exists:this.rows.has(ref.path),data:()=>this.read(ref.path)};}
  query(q){const docs=[...this.rows.entries()].filter(([path,row])=>
    path.startsWith(`${q.path}/`)&&!path.slice(q.path.length+1).includes('/')&&
    row[q.field]===q.value).slice(0,q.max).map(([path])=>({
      id:path.split('/').at(-1),data:()=>this.read(path)}));
    return {size:docs.length,docs};}
  async runTransaction(fn){const writes=[];
    const tx={get:async r=>r instanceof Query?this.query(r):this.get(r),
      set:(r,d)=>writes.push({path:r.path,data:d}),
      create:(r,d)=>writes.push({path:r.path,data:d,create:true})};
    const result=await fn(tx);
    for(const w of writes)if(w.create&&this.rows.has(w.path))
      throw new Error('duplicate_document');
    for(const w of writes)this.put(w.path,w.data);
    return result;
  }
}
const root=`institutions/${inst}`;
function setup(n=5){
  const db=new FakeDB();
  db.put(`${root}/academy_catalog/${dept}`,{institutionId:inst,recordId:dept,
    type:'department',status:'published'});
  const grants=[[teacher,['view','schedule']],[manager,['view','schedule','approve']],
    [reviewer,['view','approve']]];
  for(const [auth,rights] of grants)db.put(`${root}/academy_department_access/${T.accessKey(dept,auth.uid)}`,
    {institutionId:inst,departmentId:dept,userUid:auth.uid,rights,active:true});
  function record(id,type,payload){
    const row={schemaVersion:1,institutionId:inst,departmentId:dept,
      recordId:id,type,revision:3,workflowStatus:'approved',
      current:{...payload,active:true,approvedRevision:3},pending:null,
      lastEditorUid:manager.uid,lastReviewerUid:reviewer.uid};
    db.put(`${root}/academy_department_records/${id}`,row);
    db.put(`${root}/academy_department_audit/${id}_r3`,D.auditEvent('approve',reviewer.uid,
      null,row,options.now()));
  }
  record('term_1','term',{title:'العام الدراسي',startDate:'2026-09-01',
    endDate:'2026-12-31',timeZone:'Asia/Aden'});
  record('cohort_1','cohort',{title:'الأولى',termId:'term_1',specializationId:'spec_1',
    capacityStudents:50});
  record('staff_1','staff',{title:'المعلم',userUid:teacher.uid,role:'teacher',
    weeklyCapacityHours:12});
  record('room_1','resource',{title:'القاعة',kind:'classroom',capacityStudents:50});
  record('session_1','session',{title:'حصة الرياضيات',termId:'term_1',
    cohortId:'cohort_1',staffId:'staff_1',resourceId:'room_1',
    weekday:2,startMinute:540,endMinute:600});
  for(let i=1;i<=n;i++){
    const uid=`student_${i}`,id=`enroll_${i}`;
    record(id,'enrollment',{studentUid:uid,cohortId:'cohort_1',
      enrolledOn:'2026-09-02',sourceReference:'registered_on_server'});
    db.put(`${root}/academy_department_memberships/${D.enrollmentKey(dept,'cohort_1',uid)}`,
      {departmentId:dept,cohortId:'cohort_1',studentUid:uid,recordId:id,active:true});
  }
  return {db,record};
}
const entries=(n=5)=>Array.from({length:n},(_,i)=>({studentUid:`student_${i+1}`,
  status:i===0?'absent':i===1?'late':'present'}));
const form=(expectedRevision=0,mode='record',students=entries())=>({
  institutionId:inst,departmentId:dept,sessionId:'session_1',date,mode,
  entries:mode==='revoke'?undefined:students,
  evidenceReference:mode==='revoke'?undefined:'teacher-register-2026-11-17',
  reason:mode==='record'?undefined:'تصحيح مثبت بدفتر المتابعة ورقم المحضر',
  expectedRevision});
const dec=(recordId,action,expectedRevision)=>({institutionId:inst,departmentId:dept,
  recordId,action,expectedRevision});
async function submit(db,who=teacher,expectedRevision=0,mode='record',students=entries()){
  const saved=await S.save({db,auth:who,input:form(expectedRevision,mode,students),...options});
  const done=await S.decide({db,auth:who,input:dec(saved.recordId,'submit',saved.revision),...options});
  return done;
}
async function approve(db,recordId,revision,who=reviewer){
  return S.decide({db,auth:who,input:dec(recordId,'approve',revision),...options});
}
test('calendar, full cohort and membership proofs produce an independently reviewed sheet',async()=>{
  const {db}=setup();
  const submitted=await submit(db);
  assert.equal(submitted.status,'submitted');
  await assert.rejects(()=>approve(db,submitted.recordId,submitted.revision,teacher),
    /permission_denied/);
  const result=await approve(db,submitted.recordId,submitted.revision);
  assert.equal(result.status,'approved');
  const saved=db.read(`${root}/academy_department_attendance/${submitted.recordId}`);
  assert.equal(saved.current.occurrence.cohortId,'cohort_1');
  assert.equal(saved.current.entries.length,5);
  assert.match(saved.current.rosterDigest,/^[a-f0-9]{64}$/);
  const audit=db.read(`${root}/academy_department_attendance_audit/${submitted.recordId}_r3`);
  assert.equal(D.auditMatches(saved,audit),true);
  assert.equal(saved.current.approvedBy,reviewer.uid);
});
test('teacher cannot record another teacher session or include non-member and partial roster',async()=>{
  const {db}=setup();
  const other={uid:'teacher_9',token:teacher.token};
  const otherGrant={institutionId:inst,departmentId:dept,userUid:other.uid,
    active:true,rights:['view','schedule']};
  db.put(`${root}/academy_department_access/${T.accessKey(dept,other.uid)}`,otherGrant);
  await assert.rejects(()=>S.save({db,auth:other,input:form(),...options}),
    /teacher_not_assigned_to_session/);
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(0,'record',entries().slice(1)),
    ...options}),/attendance_roster_mismatch/);
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(0,'record',
    [...entries().slice(0,4),{studentUid:'stranger',status:'present'}]),...options}),
    /attendance_roster_mismatch/);
  assert.equal(db.rows.has(`${root}/academy_department_attendance/${A.attendanceId(dept,'session_1',date)}`),false);
});
test('holiday, canceled class and date that is not a teaching day block attendance',async()=>{
  const {db,record}=setup();
  await assert.rejects(()=>S.save({db,auth:teacher,input:{...form(),date:'2026-11-18'},
    ...options}),/session_not_scheduled_on_date/);
  record('holiday_1','holiday',{title:'عطلة',termId:'term_1',date,reason:'عطلة المؤسسة'});
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(),...options}),
    /session_not_scheduled_on_date/);
  db.rows.delete(`${root}/academy_department_records/holiday_1`);
  record('exception_1','exception',{sessionId:'session_1',date,action:'cancel',
    reason:'إلغاء بسبب فعالية رسمية'});
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(),...options}),
    /session_not_scheduled_on_date/);
});
test('rescheduling uses stable original lesson key and protects against moved-inconsistent approval',async()=>{
  const {db,record}=setup();
  record('exception_1','exception',{sessionId:'session_1',date,newDate:'2026-11-18',
    action:'move',reason:'الفعالية الدراسية',startMinute:600,endMinute:660});
  const moved={...form(),date:'2026-11-18'};
  const saved=await S.save({db,auth:teacher,input:moved,...options});
  assert.equal(saved.recordId,A.attendanceId(dept,'session_1',date));
  const sub=await S.decide({db,auth:teacher,input:dec(saved.recordId,'submit',1),...options});
  record('exception_1','exception',{sessionId:'session_1',date,newDate:'2026-11-19',
    action:'move',reason:'تحويل الموعد مجددًا',startMinute:600,endMinute:660});
  await assert.rejects(()=>approve(db,saved.recordId,sub.revision),
    /session_not_scheduled_on_date/);
});
test('separation of duties, optimistic revisions, correction and revocation remain auditable',async()=>{
  const {db}=setup();
  const submitted=await submit(db,manager);
  await assert.rejects(()=>approve(db,submitted.recordId,2,manager),
    /separation_of_duties/);
  await assert.rejects(()=>approve(db,submitted.recordId,1),/revision_conflict/);
  await approve(db,submitted.recordId,2,reviewer);
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(3),...options}),
    /correction_required/);
  const corrected=await S.save({db,auth:teacher,input:form(3,'correct',
    entries().map(e=>e.studentUid==='student_1'?{...e,status:'excused'}:e)),...options});
  const reSubmitted=await S.decide({db,auth:teacher,
    input:dec(corrected.recordId,'submit',corrected.revision),...options});
  await approve(db,corrected.recordId,reSubmitted.revision);
  const revocation=await S.save({db,auth:manager,input:{...form(6,'revoke'),
    recordId:submitted.recordId},...options});
  await S.decide({db,auth:manager,input:dec(submitted.recordId,'submit',revocation.revision),...options});
  const final=await approve(db,submitted.recordId,8);
  assert.equal(final.status,'revoked');
  const after=db.read(`${root}/academy_department_attendance/${submitted.recordId}`);
  assert.equal(after.current.active,false);
  assert.equal(after.revision,9);
  assert.equal(db.read(`${root}/academy_department_attendance_audit/${submitted.recordId}_r6`)
    .approvedSnapshot.entries[0].status,'excused');
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(9),...options}),
    /revoked_record_final/);
});
test('tampered latest audit and removed roster membership block approval atomically',async()=>{
  const {db}=setup();const sub=await submit(db);
  const before=db.rows.size;
  const id=D.enrollmentKey(dept,'cohort_1','student_1');
  db.put(`${root}/academy_department_memberships/${id}`,{departmentId:dept,
    cohortId:'cohort_1',studentUid:'student_1',recordId:'enroll_1',active:false});
  await assert.rejects(()=>approve(db,sub.recordId,sub.revision),
    /attendance_membership_integrity_failed/);
  assert.equal(db.rows.size,before);
  const audit=`${root}/academy_department_attendance_audit/${sub.recordId}_r2`;
  db.put(audit,{...db.read(audit),digest:'000000bad'});
  await assert.rejects(()=>approve(db,sub.recordId,sub.revision),
    /attendance_audit_integrity_failed/);
});
test('aggregates suppress cohorts with fewer than five students and never report grades',()=>{
  const cohortRows=(n,cohortId)=>({workflowStatus:'approved',current:{active:true,
    occurrence:{cohortId},entries:entries(n)}});
  const summary=A.approvedMetrics([cohortRows(4,'small_1'),cohortRows(5,'large_1'),
    {workflowStatus:'revoked',current:{active:false}}]);
  assert.deepEqual(summary.cohorts.find(c=>c.cohortId==='small_1'),
    {cohortId:'small_1',status:'suppressed'});
  assert.equal(summary.cohorts.find(c=>c.cohortId==='large_1').attendanceRate,80);
  assert.equal(summary.excludedCount,1);
  assert.match(summary.scope,/not_official_assessment/);
  const alert=A.approvedMetrics(Array.from({length:3},()=>({workflowStatus:'approved',
    current:{active:true,occurrence:{cohortId:'large_1'},entries:entries(5).map(e=>
      ({...e,status:e.studentUid==='student_1'?'present':'absent'}))}})));
  assert.equal(alert.cohorts[0].alert,'low_attendance');
});
test('duplicate student and unsupported status are rejected before write',async()=>{
  const {db}=setup();
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(0,'record',
    [...entries().slice(0,4),{studentUid:'student_1',status:'present'}]),...options}),
    /invalid_attendance_entries/);
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(0,'record',
    entries().map(e=>({...e,status:'passed'}))),...options}),/invalid_attendance_entries/);
});
test('cross-institution actor cannot mutate attendance or replay a foreign sheet',async()=>{
  const {db}=setup();
  const foreign={uid:'teacher_1',token:{institutionId:'school_elsewhere',
    role:'teacher',email_verified:true}};
  await assert.rejects(()=>S.save({db,auth:foreign,input:form(),...options}),
    /permission_denied/);
  const row=await S.save({db,auth:teacher,input:form(),...options});
  await assert.rejects(()=>S.save({db,auth:teacher,input:{...form(1),
    departmentId:'dept_elsewhere',recordId:row.recordId},...options}),
    /department_not_published/);
});
test('independent revocation remains possible after a previously approved class is canceled',async()=>{
  const {db,record}=setup();
  const sub=await submit(db);
  await approve(db,sub.recordId,sub.revision);
  record('exception_1','exception',{sessionId:'session_1',date,action:'cancel',
    reason:'تعليق الحصة بعد الاعتماد'});
  await assert.rejects(()=>S.save({db,auth:teacher,input:form(3,'correct'),...options}),
    /session_not_scheduled_on_date/);
  const rev=await S.save({db,auth:teacher,input:{...form(3,'revoke'),
    recordId:sub.recordId},...options});
  const pending=await S.decide({db,auth:teacher,
    input:dec(sub.recordId,'submit',rev.revision),...options});
  const result=await approve(db,sub.recordId,pending.revision);
  assert.equal(result.status,'revoked');
});
test('coverage identifies unrecorded, pending, approved and moved lesson evidence',()=>{
  const events=[{departmentId:dept,sessionId:'session_1',cohortId:'cohort_1',date},
    {departmentId:dept,sessionId:'session_2',cohortId:'cohort_1',date},
    {departmentId:dept,sessionId:'session_3',cohortId:'cohort_1',date:'2026-11-18',
      originalDate:date}];
  const sheets=[
    {recordId:A.attendanceId(dept,'session_1',date),date,workflowStatus:'submitted'},
    {recordId:A.attendanceId(dept,'session_3',date),date,
      workflowStatus:'approved',current:{active:true}}];
  const result=A.coverageReport(events,sheets);
  assert.deepEqual(result.totals,{scheduled:3,approved:0,missing:1,
    approvedPendingAmendment:0,awaitingApproval:1,revoked:0,
    rescheduledAfterRecord:1,scheduleChangedAfterApproval:0});
  assert.deepEqual(result.events.map(e=>e.state),
    ['awaiting_approval','missing','rescheduled_after_record']);
});
test('coverage flags an old approval when schedule or room changes after approval',()=>{
  const event={departmentId:dept,sessionId:'session_1',date,cohortId:'cohort_1',
    termId:'term_1',staffId:'staff_1',resourceId:'room_2',
    startMinute:540,endMinute:600};
  const sheet={recordId:A.attendanceId(dept,'session_1',date),date,
    workflowStatus:'approved',current:{active:true,occurrence:{...event,resourceId:'room_1'}}};
  const result=A.coverageReport([event],[sheet]);
  assert.equal(result.events[0].state,'schedule_changed_after_approval');
  assert.equal(result.totals.scheduleChangedAfterApproval,1);
});
test('draft correction does not hide already approved attendance in reporting',()=>{
  const approved={workflowStatus:'submitted',recordId:A.attendanceId(dept,'session_1',date),
    date,current:{active:true,entries:entries(5),
      occurrence:{cohortId:'cohort_1',sessionId:'session_1',date}},
    pending:{mode:'correct',entries:entries(5).map(e=>({...e,status:'absent'}))}};
  const metrics=A.approvedMetrics([approved]);
  assert.equal(metrics.cohorts[0].attendanceRate,80);
  const coverage=A.coverageReport([{
    departmentId:dept,sessionId:'session_1',cohortId:'cohort_1',date}],
  [approved]);
  assert.equal(coverage.totals.approvedPendingAmendment,1);
  assert.equal(coverage.events[0].state,'approved_pending_amendment');
});
