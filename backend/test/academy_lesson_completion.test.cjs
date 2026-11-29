'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Q=require('../functions/academy_practice_quizzes_logic.cjs');
const {runLearningActivity}=require('../functions/academy_learning_activity_transaction.cjs');
const {runPracticeQuiz}=require('../functions/academy_practice_quizzes_transaction.cjs');
const {runTraining}=require('../functions/academy_training_assignments_transaction.cjs');
const {buildActivity}=require('../functions/academy_learning_activity_logic.cjs');
const {runCourseProgress}=require('../functions/academy_course_progress_transaction.cjs');
const {runLearningCompletion}=require('../functions/academy_lesson_completion_transaction.cjs');
const H=require('../functions/academy_lesson_completion_logic.cjs');
const {PAGE,SCOPE,pageResponse}=require('../functions/academy_course_progress_logic.cjs');
const L=require('../functions/academy_training_assignments_logic.cjs');
const P=require('../functions/academy_program_admissions_logic.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const I='school_01',root=`institutions/${I}`;
const task='qz_0123456789ABCDEFGHIJKL';
const actor=(uid,role)=>({uid,token:{institutionId:I,role,email_verified:true}});
const teacher=actor('teacher_01','teacher'),admin=actor('admin_01','admin'),
  student=actor('student_01','student'),other=actor('other_01','student'),
  teacher2=actor('teacher_02','teacher'),admin2=actor('admin_02','admin');
class Query {
  constructor(path,filters=[],cursor=null,n=null){this.query=true;this.path=path;
    this.filters=filters;this.cursor=cursor;this.n=n;}
  where(field,operator,value){return new Query(this.path,[...this.filters,{field,operator,value}],this.cursor,this.n);}
  orderBy(field){if(field!=='__name__')throw new Error('unsupported_test_order');return this;}
  startAfter(cursor){return new Query(this.path,this.filters,cursor,this.n);}
  limit(n){return new Query(this.path,this.filters,this.cursor,n);}
}
class DB {
  constructor(){this.docs=new Map();this.counter=0;this.abort=false;this.queue=Promise.resolve();}
  doc(path){return {path,id:path.split('/').at(-1),collection:name=>this.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id||`auto_${++this.counter}`}`),
    where:(field,op,value)=>new Query(path).where(field,op,value)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  get(path){return this.docs.get(path);}
  async runTransaction(cb){
    const run=this.queue.then(async()=>{
      const writes=[];
      const tx={get:async ref=>{
        if(ref.query){const items=[...this.docs.entries()].filter(([path,row])=>
          path.startsWith(ref.path+'/')&&!path.slice(ref.path.length+1).includes('/')&&
          ref.filters.every(f=>f.operator==='=='&&row[f.field]===f.value)&&
          (ref.cursor===null||path.split('/').at(-1)>ref.cursor))
          .sort((a,b)=>a[0].localeCompare(b[0])).slice(0,ref.n);
          return {size:items.length,docs:items.map(([path,row])=>({id:path.split('/').at(-1),
            data:()=>structuredClone(row)}))};}
        const row=this.docs.get(ref.path);
        return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};
      },create:(ref,row)=>writes.push(['create',ref.path,row]),
        set:(ref,row)=>writes.push(['set',ref.path,row])};
      const result=await cb(tx);
      if(this.abort)throw new Error('transaction_aborted');
      for(const [kind,path] of writes)if(kind==='create'&&this.docs.has(path))
        throw new Error('create_conflict');
      for(const [_,path,row] of writes)this.put(path,row);
      return result;
    });
    this.queue=run.catch(()=>{});return run;
  }
}
function fixture(){
  const db=new DB();
  const common={institutionId:I,status:'published',revision:3};
  for(const [id,type,parentId,more] of [
    ['field_1','field',null,{}],
    ['dept_1','department','field_1',{}],
    ['spec_1','discipline','field_1',{departmentId:'dept_1'}],
    ['track_1','track','spec_1',{}],
    ['program_1','program','track_1',{}],
    ['course_1','course','program_1',{outline:[{id:'unit_1'}]}],
    ['lesson_1','lesson','course_1',{unitId:'unit_1',lastEditorUid:'teacher_01'}],
  ])db.put(`${root}/academy_catalog/${id}`,
    {...common,recordId:id,type,parentId,...more});
  for(const uid of ['admin_01','admin_02','teacher_01'])db.put(
    `${root}/academy_department_access/${T.accessKey('dept_1',uid)}`,
    {departmentId:'dept_1',userUid:uid,active:true,rights:uid==='teacher_01'?['view','edit']:['view','approve']});
  const admission={institutionId:I,programId:'program_1',studentUid:student.uid,
    status:'admitted',revision:2,requestedOn:'2026-11-10',lastActorUid:'admin_01',lastReason:null};
  db.put(`${root}/academy_program_admissions/program_1/applications/${student.uid}`,admission);
  db.put(`${root}/academy_program_admissions/program_1/audit/${student.uid}_r2`,
    {revision:2,digest:P.digest(admission)});
  const record=(id,type,current)=>({schemaVersion:1,institutionId:I,departmentId:'dept_1',
    recordId:id,type,revision:3,workflowStatus:'approved',current:{...current,active:true}});
  for(const item of [
    record('term_1','term',{startDate:'2026-09-01',endDate:'2027-02-28'}),
    record('cohort_1','cohort',{title:'المستوى الأول',termId:'term_1',specializationId:'spec_1',
      trackId:'track_1',capacityStudents:20}),
    record('enroll_1','enrollment',{studentUid:student.uid,cohortId:'cohort_1',
      enrolledOn:'2026-11-10',sourceReference:'approved-independent-registrar'}),
  ]){
    db.put(`${root}/academy_department_records/${item.recordId}`,item);
    db.put(`${root}/academy_department_audit/${item.recordId}_r3`,
      {institutionId:I,departmentId:'dept_1',recordId:item.recordId,
        revision:item.revision,digest:D.digestState(item)});
  }
  db.put(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',student.uid)}`,
    {institutionId:I,departmentId:'dept_1',cohortId:'cohort_1',studentUid:student.uid,
      recordId:'enroll_1',active:true});
  const call=(uid,action,data={},day='2026-11-20')=>runPracticeQuiz({db,auth:uid,
    input:{institutionId:I,action,...data},
    now:()=>new Date(`${day}T12:00:00Z`),serverTimestamp:()=>'<now>'});
  const recordPath=`${root}/academy_training_assignments/${task}`;
  const submissionPath=`${root}/academy_training_submissions/${Q.attemptId(task,student.uid)}`;
  return {db,call,recordPath,submissionPath};
}


function ready(){
  const f=fixture();
  Object.assign(f.db.get(`${root}/academy_catalog/lesson_1`),{
    title:'مقدمة تدريبية موثقة',sequence:1,durationSeconds:90});
  Object.assign(f.db.get(`${root}/academy_catalog/course_1`),{
    title:'دورة مكثفة',lastEditorUid:teacher.uid});
  const call=(who,action,extra={})=>runLearningCompletion({db:f.db,auth:who,
    input:{institutionId:I,action,courseId:'course_1',lessonId:'lesson_1',
      cohortId:'cohort_1',studentUid:student.uid,...extra},
    now:()=>new Date('2026-11-21T12:00:00Z'),serverTimestamp:()=>'<now>'});
  return {f,call};
}
async function approvedOne(r){
  const request=await r.call(student,'requestLesson',{expectedRevision:0,
    note:'قرأت الدرس ودرست محتواه'});
  assert.equal(request.record.status,'requested');
  const verified=await r.call(teacher,'verifyLesson',{expectedRevision:1,
    note:'راجعت إنجاز الطالب أثناء جلسة التعلم'});
  assert.equal(verified.record.status,'verified');
  const approved=await r.call(admin,'approveLesson',{expectedRevision:2});
  assert.equal(approved.record.status,'approved');
  return approved;
}
test('student must request, teacher verify, independent administrator approve before lesson is complete',async()=>{
  const r=ready();
  assert.equal((await r.call(student,'lessonStatus')).current,'not_requested');
  assert.equal((await r.call(student,'courseStatus')).allApproved,false);
  await assert.rejects(r.call(student,'approveLesson',{expectedRevision:0}),/completion_request_required|permission_denied/);
  await approvedOne(r);
  const lesson=await r.call(student,'lessonStatus');
  assert.equal(lesson.current,'approved');
  assert.equal(lesson.record.completedOn,'2026-11-21');
  const course=await r.call(student,'courseStatus');
  assert.equal(course.allApproved,true);
  assert.equal(course.status,'not_requested');
  assert.equal(course.lessonCount,1);
  assert.doesNotMatch(JSON.stringify(course),/answerText|correctIndex|choices|certificateId|officialGrade/);
  const final=await r.call(admin2,'approveCourse',{expectedRevision:0});
  assert.equal(final.record.status,'approved');
  assert.equal((await r.call(student,'courseStatus')).status,'approved');
});
test('course cannot be approved while any published lesson lacks independent approval',async()=>{
  const r=ready();
  await assert.rejects(r.call(admin,'approveCourse',{expectedRevision:0}),
    /completion_lessons_not_approved/);
  await approvedOne(r);
  const other={...r.f.db.get(`${root}/academy_catalog/lesson_1`),
    recordId:'lesson_2',title:'الدرس الإضافي',sequence:2};
  r.f.db.put(`${root}/academy_catalog/lesson_2`,other);
  const report=await r.call(student,'courseStatus');
  assert.equal(report.allApproved,false);
  assert.equal(report.lessonCount,2);
  assert.equal(report.lessons.find(x=>x.lessonId==='lesson_2').status,'not_requested');
  await assert.rejects(r.call(admin,'approveCourse',{expectedRevision:0}),
    /completion_lessons_not_approved/);
});
test('new published lesson or updated lesson makes a previously approved course stale',async()=>{
  const r=ready();await approvedOne(r);
  await r.call(admin,'approveCourse',{expectedRevision:0});
  r.f.db.put(`${root}/academy_catalog/lesson_2`,{
    ...r.f.db.get(`${root}/academy_catalog/lesson_1`),
    recordId:'lesson_2',title:'درس جديد',sequence:2});
  const result=await r.call(student,'courseStatus');
  assert.equal(result.status,'stale');
  const q=ready();await approvedOne(q);
  q.f.db.get(`${root}/academy_catalog/lesson_1`).revision=4;
  assert.equal((await q.call(student,'lessonStatus')).current,'stale');
  assert.equal((await q.call(student,'courseStatus')).allApproved,false);
});
test('rejection and revocation require reasons; revised request always needs a new teacher check',async()=>{
  const r=ready();
  await r.call(student,'requestLesson',{expectedRevision:0});
  await assert.rejects(r.call(admin,'rejectLesson',{expectedRevision:1,reason:'لا'}),
    /completion_note_required/);
  await r.call(admin,'rejectLesson',{expectedRevision:1,
    reason:'لم يصل دليل مراجعة كافٍ لإثبات الإنجاز'});
  assert.equal((await r.call(student,'lessonStatus')).current,'rejected');
  await r.call(student,'requestLesson',{expectedRevision:2});
  await r.call(teacher,'verifyLesson',{expectedRevision:3,
    note:'تم التحقق من التعلم بشكل فردي'});
  await r.call(admin2,'approveLesson',{expectedRevision:4});
  const revoked=await r.call(admin,'revokeLesson',{expectedRevision:5,
    reason:'تم إلغاء توثيق الدرس بعد اكتشاف تعارض مع السجل'});
  assert.equal(revoked.record.status,'revoked');
  assert.equal((await r.call(student,'courseStatus')).allApproved,false);
});
test('authorization: strangers, untrusted teachers, missing grants and wrong students denied',async()=>{
  const r=ready();
  await assert.rejects(r.call(other,'requestLesson',{expectedRevision:0}),
    /program_admission_required/);
  await r.call(student,'requestLesson',{expectedRevision:0});
  await assert.rejects(r.call(teacher2,'verifyLesson',{expectedRevision:1,
    note:'تمت مراجعة المحتوى التدريبي'}),/permission_denied/);
  const grantKey=T.accessKey('dept_1',teacher.uid);
  r.f.db.get(`${root}/academy_department_access/${grantKey}`).active=false;
  await assert.rejects(r.call(teacher,'verifyLesson',{expectedRevision:1,
    note:'تم التحقق من محتوى الدرس'}),/permission_denied/);
  await assert.rejects(r.call(student,'approveCourse',{expectedRevision:0}),
    /permission_denied|completion_lessons_not_approved/);
  await assert.rejects(r.call(admin,'approveLesson',{expectedRevision:1}),
    /separation_of_duties/);
});
test('tampering a signed completion row or its audit denies reads and updates',async()=>{
  const r=ready();const response=await r.call(student,'requestLesson',{expectedRevision:0});
  const id=response.record.recordId;
  r.f.db.get(`${root}/academy_lesson_completions/${id}`).studentNote='forged';
  await assert.rejects(r.call(student,'lessonStatus'),/completion_audit_integrity_failed/);
  const fresh=ready();const item=await fresh.call(student,'requestLesson',{expectedRevision:0});
  fresh.f.db.get(`${root}/academy_lesson_completion_audit/${item.record.recordId}_r1`).digest='bad';
  await assert.rejects(fresh.call(student,'lessonStatus'),/completion_audit_integrity_failed/);
});
test('revision conflicts and transaction failures do not create phantom approvals',async()=>{
  const r=ready();await r.call(student,'requestLesson',{expectedRevision:0});
  await assert.rejects(r.call(teacher,'verifyLesson',{expectedRevision:0,
    note:'تم التحقق من الاستيعاب'}),/revision_conflict/);
  r.f.db.abort=true;
  await assert.rejects(r.call(teacher,'verifyLesson',{expectedRevision:1,
    note:'تم التحقق من استيعاب الدرس'}),/transaction_aborted/);
  assert.equal(r.f.db.get(`${root}/academy_lesson_completions/${
    H.entryId('lesson','course_1','lesson_1','cohort_1','enroll_1',student.uid)}`).status,'requested');
});
test('course certificate-like claim is impossible with zero or more than 100 published lessons',async()=>{
  const r=ready();r.f.db.get(`${root}/academy_catalog/lesson_1`).status='draft';
  await assert.rejects(r.call(student,'courseStatus'),/completion_no_published_lessons/);
  const large=ready();for(let i=2;i<=101;i++){
    large.f.db.put(`${root}/academy_catalog/lesson_${i}`,
      {...large.f.db.get(`${root}/academy_catalog/lesson_1`),
        recordId:`lesson_${i}`,sequence:i});
  }
  const status=await large.call(student,'courseStatus');
  assert.equal(status.largeCourse,true);
  assert.equal(status.allApproved,false);
  assert.equal(status.lessonCount,null);
  await assert.rejects(large.call(admin,'approveCourse',{expectedRevision:0}),
    /completion_lesson_count_requires_batching/);
});
test('a changed lesson can be re-requested without an irrevocable stale-state deadlock',async()=>{
  const r=ready();await approvedOne(r);
  r.f.db.get(`${root}/academy_catalog/lesson_1`).revision=4;
  assert.equal((await r.call(student,'lessonStatus')).current,'stale');
  const reopened=await r.call(student,'requestLesson',{expectedRevision:3,
    note:'أعدت دراسة النسخة الجديدة من الدرس'});
  assert.equal(reopened.record.status,'requested');
  await r.call(teacher,'verifyLesson',{expectedRevision:4,
    note:'راجعت التعلم على النسخة الحديثة'});
  await r.call(admin,'approveLesson',{expectedRevision:5});
  assert.equal((await r.call(student,'lessonStatus')).current,'approved');
});
test('a stale course may be independently re-approved once all new lessons are verified',async()=>{
  const r=ready();await approvedOne(r);
  await r.call(admin,'approveCourse',{expectedRevision:0});
  r.f.db.get(`${root}/academy_catalog/course_1`).revision=4;
  assert.equal((await r.call(student,'courseStatus')).status,'stale');
  await r.call(student,'requestLesson',{expectedRevision:3});
  await r.call(teacher,'verifyLesson',{expectedRevision:4,
    note:'تحقق المعلم من محتوى الدورة المعدل'});
  await r.call(admin2,'approveLesson',{expectedRevision:5});
  assert.equal((await r.call(student,'courseStatus')).allApproved,true);
  await r.call(admin,'approveCourse',{expectedRevision:1});
  assert.equal((await r.call(student,'courseStatus')).status,'approved');
});
test('teacher with lesson-authoring and department edit grant may inspect an assigned completion',async()=>{
  const r=ready();await r.call(student,'requestLesson',{expectedRevision:0});
  const report=await r.call(teacher,'lessonStatus');
  assert.equal(report.current,'requested');
  assert.equal(report.record.studentUid,student.uid);
});
test('independent enrollment replacement invalidates every old course and lesson completion proof',async()=>{
  const r=ready();await approvedOne(r);
  await r.call(admin,'approveCourse',{expectedRevision:0});
  const record={schemaVersion:1,institutionId:I,departmentId:'dept_1',
    recordId:'enroll_2',type:'enrollment',revision:1,workflowStatus:'approved',
    current:{active:true,studentUid:student.uid,cohortId:'cohort_1',
      enrolledOn:'2026-11-10',sourceReference:'independent-reenrollment'}};
  r.f.db.put(`${root}/academy_department_records/enroll_2`,record);
  r.f.db.put(`${root}/academy_department_audit/enroll_2_r1`,{
    institutionId:I,departmentId:'dept_1',recordId:'enroll_2',revision:1,
    digest:D.digestState(record)});
  const key=D.enrollmentKey('dept_1','cohort_1',student.uid);
  r.f.db.get(`${root}/academy_department_memberships/${key}`).recordId='enroll_2';
  assert.equal((await r.call(student,'lessonStatus')).current,'not_requested');
  const status=await r.call(student,'courseStatus');
  assert.equal(status.status,'not_requested');
  assert.equal(status.allApproved,false);
});
test('an approved course may be revoked with reason and audit while never producing a certificate',async()=>{
  const r=ready();await approvedOne(r);
  const final=await r.call(admin,'approveCourse',{expectedRevision:0});
  await assert.rejects(r.call(admin,'revokeCourse',{expectedRevision:1,reason:'short'}),
    /completion_note_required/);
  await r.call(admin2,'revokeCourse',{expectedRevision:1,
    reason:'تم اكتشاف خطأ في مراجعة سجل الإنجاز'});
  const state=await r.call(student,'courseStatus');
  assert.equal(state.status,'revoked');
  assert.equal(state.record.revision,2);
  assert.equal(state.record.reviewReason,'تم اكتشاف خطأ في مراجعة سجل الإنجاز');
  assert.equal(final.record.status,'approved');
  assert.equal('certificateId' in state,false);
});


test('V6.30 bounded cohort course supports 41 published lessons without false completion',async()=>{
  const r=ready();for(let i=2;i<=41;i++)r.f.db.put(`${root}/academy_catalog/lesson_${i}`,
    {...r.f.db.get(`${root}/academy_catalog/lesson_1`),recordId:`lesson_${i}`,sequence:i});
  const state=await r.call(student,'courseStatus');
  assert.equal(state.lessonCount,41);assert.equal(state.allApproved,false);
  await assert.rejects(r.call(admin,'approveCourse',{expectedRevision:0}),
    /completion_lessons_not_approved/);
});
test('V6.30 review inbox shows audit-backed pending approvals only to granted admins',async()=>{
  const r=ready();
  await r.call(student,'requestLesson',{expectedRevision:0});
  await r.call(teacher,'verifyLesson',{expectedRevision:1,note:'تم التحقق من إنجاز الدرس ومحتواه'});
  const query={courseId:'course_1',cohortId:'cohort_1',status:'verified'};
  const result=await r.call(admin,'reviewQueue',query);
  assert.equal(result.items.length,1);
  assert.equal(result.items[0].studentUid,student.uid);
  assert.equal(result.items[0].lessonId,'lesson_1');
  assert.equal(result.items[0].stale,false);
  assert.equal(result.nextCursor,null);
  assert.equal((await r.call(admin,'reviewQueue',{...query,status:'requested'})).items.length,0);
  await assert.rejects(r.call(student,'reviewQueue',query),/permission_denied/);
  await assert.rejects(r.call(teacher,'reviewQueue',query),/permission_denied/);
  await assert.rejects(r.call(admin,'reviewQueue',{...query,status:'approved'}),/invalid_review_queue_status/);
  r.f.db.get(`${root}/academy_department_access/${T.accessKey('dept_1',admin.uid)}`).rights=['view'];
  await assert.rejects(r.call(admin,'reviewQueue',query),/department_permission_denied|permission_denied/);
});
test('V6.30 review inbox rejects forged audit and revoked enrollment',async()=>{
  const r=ready();const req=await r.call(student,'requestLesson',{expectedRevision:0});
  r.f.db.get(`${root}/academy_lesson_completion_audit/${req.record.recordId}_r1`).digest='forged';
  await assert.rejects(r.call(admin,'reviewQueue',{courseId:'course_1',cohortId:'cohort_1',status:'requested'}),
    /completion_audit_integrity_failed/);
  const fresh=ready();await fresh.call(student,'requestLesson',{expectedRevision:0});
  fresh.f.db.get(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',student.uid)}`).active=false;
  await assert.rejects(fresh.call(admin,'reviewQueue',{courseId:'course_1',cohortId:'cohort_1',status:'requested'}),
    /active_course_enrollment_required/);
});

// V6.31 — durable private in-app notifications and anonymized cohort reporting.
const {runLearningInbox}=require('../functions/academy_learning_inbox_transaction.cjs');
const InboxLogic=require('../functions/academy_learning_inbox_logic.cjs');
const {SCOPE:COHORT_REPORT_SCOPE}=require('../functions/academy_completion_cohort_report.cjs');
function inbox(db,who,action,data={}){
  return runLearningInbox({db,auth:who,input:{institutionId:I,action,...data},
    now:()=>new Date('2026-11-21T12:00:00Z'),serverTimestamp:()=>'<now>'});
}
test('V6.31 lesson request sends an audited private teacher notice, never an open student roster',async()=>{
  const r=ready();await r.call(student,'requestLesson',{expectedRevision:0});
  const teacherInbox=await inbox(r.f.db,teacher,'page');
  assert.equal(teacherInbox.scope,InboxLogic.SCOPE);
  assert.equal(teacherInbox.items.length,1);
  assert.equal(teacherInbox.items[0].eventType,'requestLesson');
  assert.equal(teacherInbox.items[0].courseId,'course_1');
  assert.equal(teacherInbox.items[0].status,'unread');
  assert.equal((await inbox(r.f.db,student,'page')).items.length,0);
  assert.equal((await inbox(r.f.db,other,'page')).items.length,0);
  assert.doesNotMatch(JSON.stringify(teacherInbox),/student_01|answerText|officialGrade|correctIndex/);
  await assert.rejects(inbox(r.f.db,student,'read',{
    notificationId:teacherInbox.items[0].notificationId,expectedRevision:1}),
    /learning_notification_integrity_failed/);
});
test('V6.31 request, independent teacher verification and admin approval generate student decisions',async()=>{
  const r=ready();await approvedOne(r);
  const messages=await inbox(r.f.db,student,'page');
  assert.deepEqual(messages.items.map(x=>x.eventType).sort(),
    ['approveLesson','verifyLesson']);
  assert.equal(messages.items.every(x=>x.status==='unread'),true);
  await r.call(admin,'approveCourse',{expectedRevision:0});
  const updated=await inbox(r.f.db,student,'page');
  assert.deepEqual(updated.items.map(x=>x.eventType).sort(),
    ['approveCourse','approveLesson','verifyLesson']);
  assert.equal(updated.items.every(x=>!('studentUid' in x)),true);
});
test('V6.31 read receipts are revision-checked, idempotency-protected and audit-backed',async()=>{
  const r=ready();await approvedOne(r);
  const messages=await inbox(r.f.db,student,'page');
  const id=messages.items[0].notificationId;
  await assert.rejects(inbox(r.f.db,student,'read',{
    notificationId:id,expectedRevision:999}),/revision_conflict/);
  const changed=await inbox(r.f.db,student,'read',{
    notificationId:id,expectedRevision:1});
  assert.equal(changed.item.status,'read');
  assert.equal(changed.item.revision,2);
  assert.equal(changed.item.readOn,'2026-11-21');
  await assert.rejects(inbox(r.f.db,student,'read',{
    notificationId:id,expectedRevision:2}),/notification_already_read/);
  const check=(await inbox(r.f.db,student,'page')).items.find(x=>x.notificationId===id);
  assert.equal(check.status,'read');
  r.f.db.get(`${root}/academy_learning_notification_audit/${id}_r2`).digest='forged';
  await assert.rejects(inbox(r.f.db,student,'page'),/learning_notification_audit_failed/);
});
test('V6.31 inbox rejects tenant substitution, unknown action, and forged source binding',async()=>{
  const r=ready();await r.call(student,'requestLesson',{expectedRevision:0});
  await assert.rejects(inbox(r.f.db,teacher,'page',{institutionId:'other_inst'}),/permission_denied/);
  await assert.rejects(inbox(r.f.db,teacher,'erase'),/invalid_learning_inbox_action/);
  const msg=(await inbox(r.f.db,teacher,'page')).items[0];
  r.f.db.get(`${root}/academy_learning_notifications/${msg.notificationId}`).sourceRevision=3;
  await assert.rejects(inbox(r.f.db,teacher,'page'),/learning_notification_integrity_failed/);
});
test('V6.31 administrative cohort report is PII-free and checks current registration and audit',async()=>{
  const r=ready();await approvedOne(r);await r.call(admin,'approveCourse',{expectedRevision:0});
  const input={status:'approved',cohortId:'cohort_1'};
  const report=await r.call(admin,'cohortReport',input);
  assert.equal(report.scope,COHORT_REPORT_SCOPE);
  assert.equal(report.pageCount,1);assert.equal(report.items[0].lessonCount,1);
  assert.equal(report.items[0].status,'approved');
  assert.equal(report.nextCursor,null);
  assert.doesNotMatch(JSON.stringify(report),/student_01|enroll_1|certificate|officialGrade/);
  await assert.rejects(r.call(student,'cohortReport',input),/permission_denied/);
  await assert.rejects(r.call(teacher,'cohortReport',input),/permission_denied/);
  const key=D.enrollmentKey('dept_1','cohort_1',student.uid);
  r.f.db.get(`${root}/academy_department_memberships/${key}`).active=false;
  await assert.rejects(r.call(admin,'cohortReport',input),/active_course_enrollment_required/);
});
test('V6.31 report requires approval grant and refuses forged course completion audit',async()=>{
  const r=ready();await approvedOne(r);
  const completed=await r.call(admin,'approveCourse',{expectedRevision:0});
  const params={status:'approved',cohortId:'cohort_1'};
  const grant=r.f.db.get(`${root}/academy_department_access/${T.accessKey('dept_1',admin.uid)}`);
  grant.rights=['view'];
  await assert.rejects(r.call(admin,'cohortReport',params),/department_permission_denied/);
  grant.rights=['view','approve'];
  r.f.db.get(`${root}/academy_course_completion_audit/${completed.record.recordId}_r1`).digest='forged';
  await assert.rejects(r.call(admin,'cohortReport',params),/completion_audit_integrity_failed/);
});
test('V6.31 cohort reports paginate with no student details or invented cohort denominators',async()=>{
  const r=ready();await approvedOne(r);await r.call(admin,'approveCourse',{expectedRevision:0});
  const lesson=r.f.db.get(`${root}/academy_catalog/lesson_1`);
  const course=r.f.db.get(`${root}/academy_catalog/course_1`);
  for(let i=2;i<=7;i++){
    const who=`student_${String(i).padStart(2,'0')}`;
    const admission={...r.f.db.get(`${root}/academy_program_admissions/program_1/applications/${student.uid}`),studentUid:who};
    r.f.db.put(`${root}/academy_program_admissions/program_1/applications/${who}`,admission);
    r.f.db.put(`${root}/academy_program_admissions/program_1/audit/${who}_r2`,
      {revision:2,digest:P.digest(admission)});
    const enrollmentId=`enroll_${i}`,enrollment={schemaVersion:1,institutionId:I,
      departmentId:'dept_1',recordId:enrollmentId,type:'enrollment',revision:3,
      workflowStatus:'approved',current:{active:true,studentUid:who,cohortId:'cohort_1',
        enrolledOn:'2026-11-10',sourceReference:'approved-independent-registrar'}};
    r.f.db.put(`${root}/academy_department_records/${enrollmentId}`,enrollment);
    r.f.db.put(`${root}/academy_department_audit/${enrollmentId}_r3`,{
      institutionId:I,departmentId:'dept_1',recordId:enrollmentId,
      revision:3,digest:D.digestState(enrollment)});
    r.f.db.put(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',who)}`,
      {institutionId:I,departmentId:'dept_1',cohortId:'cohort_1',studentUid:who,
        recordId:enrollmentId,active:true});
    const id=H.entryId('course','course_1',null,'cohort_1',enrollmentId,who);
    const row={recordId:id,kind:'course',institutionId:I,courseId:'course_1',
      studentUid:who,cohortId:'cohort_1',enrollmentRecordId:enrollmentId,
      courseRevision:course.revision,lessonSetDigest:H.lessonSetDigest(course,[lesson]),
      lessonCount:1,status:'approved',revision:1,requestedOn:'2026-11-21',
      studentNote:'',verifierUid:null,verifierNote:null,approverUid:admin.uid,
      reviewReason:'',completedOn:'2026-11-21'};
    r.f.db.put(`${root}/academy_course_completions/${id}`,row);
    r.f.db.put(`${root}/academy_course_completion_audit/${id}_r1`,{
      recordId:id,revision:1,digest:L.digest(row),action:'approveCourse',
      actorUid:admin.uid,at:'<now>',schemaVersion:1});
  }
  const first=await r.call(admin,'cohortReport',{status:'approved',cohortId:'cohort_1'});
  assert.equal(first.pageCount,5);
  assert.ok(first.nextCursor);
  const second=await r.call(admin,'cohortReport',{status:'approved',cohortId:'cohort_1',
    cursor:first.nextCursor});
  assert.equal(second.pageCount,2);
  assert.equal(second.nextCursor,null);
  assert.doesNotMatch(JSON.stringify({...first,...second}),/student_0[1-7]|enroll_[1-7]|"studentUid"|"enrollmentRecordId"|"cohortPopulation"/);
});

// V6.33: sessioned, epoch-guarded batch proof of independently approved lessons.
const Batch=require('../functions/academy_completion_batch_logic.cjs');
function seedLarge(r,count=101){
  const origin=r.f.db.get(`${root}/academy_catalog/lesson_1`);
  for(let index=1;index<=count;index++){
    const lessonId=`lesson_${index}`;
    if(index!==1)r.f.db.put(`${root}/academy_catalog/${lessonId}`,{
      ...origin,recordId:lessonId,title:`درس رقم ${index}`,sequence:index});
    const id=H.entryId('lesson','course_1',lessonId,'cohort_1','enroll_1',student.uid);
    const row={recordId:id,kind:'lesson',institutionId:I,courseId:'course_1',
      lessonId,studentUid:student.uid,cohortId:'cohort_1',enrollmentRecordId:'enroll_1',
      lessonRevision:3,courseRevision:3,status:'approved',revision:3,
      requestedOn:'2026-11-20',studentNote:'درست الدرس',verifierUid:teacher.uid,
      verifierNote:'تم التحقق من إنجاز الدرس',approverUid:admin.uid,
      reviewReason:'',completedOn:'2026-11-21'};
    r.f.db.put(`${root}/academy_lesson_completions/${id}`,row);
    r.f.db.put(`${root}/academy_lesson_completion_audit/${id}_r3`,{
      recordId:id,revision:3,digest:L.digest(row),action:'approveLesson',
      actorUid:admin.uid,at:'<now>',schemaVersion:1});
  }
}
async function batchProgress(r,count=101){
  seedLarge(r,count);
  let batch=(await r.call(admin,'startCourseBatch',{expectedRevision:0})).batch;
  const stages=[];
  while(batch.status==='scanning'){
    batch=(await r.call(admin,'advanceCourseBatch',{expectedRevision:batch.revision})).batch;
    stages.push(batch.processed);
  }
  return {batch,stages};
}
test('V6.33 large course requires an audited scan before independent approval',async()=>{
  const r=ready();const {batch,stages}=await batchProgress(r,101);
  assert.deepEqual(stages,[20,40,60,80,100,101]);
  assert.equal(batch.status,'ready');
  assert.equal(batch.pages,6);
  assert.equal((await r.call(student,'courseStatus')).largeCourse,true);
  assert.equal((await r.call(student,'courseStatus')).status,'not_requested');
  await assert.rejects(r.call(admin,'finishCourseBatch',{
    expectedRevision:batch.revision,expectedCourseRevision:5}),/revision_conflict/);
  const finished=await r.call(admin,'finishCourseBatch',{
    expectedRevision:batch.revision,expectedCourseRevision:0});
  assert.equal(finished.batch.status,'completed');
  assert.equal(finished.record.status,'approved');
  const status=await r.call(student,'courseStatus');
  assert.equal(status.status,'approved');
  assert.equal(status.lessonCount,101);
  assert.equal(status.largeCourse,true);
  assert.equal(status.allApproved,true);
  assert.equal(status.lessons.length,0); // Never return a massive student roster.
  assert.doesNotMatch(JSON.stringify(status),/officialGrade|certificateId|answerText/);
  await assert.rejects(r.call(admin,'finishCourseBatch',{
    expectedRevision:batch.revision,expectedCourseRevision:0}),/revision_conflict/);
});
test('V6.33 rejects unsigned lesson approval and never advances a failed page',async()=>{
  const r=ready();seedLarge(r);
  const started=await r.call(admin,'startCourseBatch',{expectedRevision:0});
  const forgedId=H.entryId('lesson','course_1','lesson_100','cohort_1','enroll_1',student.uid);
  r.f.db.get(`${root}/academy_lesson_completion_audit/${forgedId}_r3`).digest='forged';
  await assert.rejects(r.call(admin,'advanceCourseBatch',{
    expectedRevision:started.batch.revision}),/completion_audit_integrity_failed/);
  const state=await r.call(admin,'batchStatus');
  assert.equal(state.batch.revision,1);
  assert.equal(state.batch.processed,0);
});
test('V6.33 missing lesson approval fails closed, even when most pages pass',async()=>{
  const r=ready();seedLarge(r);
  const started=await r.call(admin,'startCourseBatch',{expectedRevision:0});
  const id=H.entryId('lesson','course_1','lesson_101','cohort_1','enroll_1',student.uid);
  r.f.db.get(`${root}/academy_lesson_completions/${id}`).status='requested';
  // Update signed receipt too, so rejection checks the actual status.
  const row=r.f.db.get(`${root}/academy_lesson_completions/${id}`);
  r.f.db.get(`${root}/academy_lesson_completion_audit/${id}_r3`).digest=L.digest(row);
  await assert.rejects(r.call(admin,'advanceCourseBatch',{
    expectedRevision:started.batch.revision}),/completion_lessons_not_approved/);
  assert.equal((await r.call(admin,'batchStatus')).batch.processed,0);
});
test('V6.33 catalog edit epoch invalidates a partially scanned snapshot',async()=>{
  const r=ready();seedLarge(r);
  const started=await r.call(admin,'startCourseBatch',{expectedRevision:0});
  const advanced=await r.call(admin,'advanceCourseBatch',{
    expectedRevision:started.batch.revision});
  assert.equal(advanced.batch.processed,20);
  r.f.db.put(`${root}/academy_course_catalog_epochs/course_1`,{
    schemaVersion:1,institutionId:I,courseId:'course_1',recordId:'course_1',revision:1});
  await assert.rejects(r.call(admin,'advanceCourseBatch',{
    expectedRevision:advanced.batch.revision}),/completion_snapshot_stale_restart_required/);
  assert.equal((await r.call(admin,'batchStatus')).batch.processed,20);
  const restarted=await r.call(admin,'startCourseBatch',{
    expectedRevision:advanced.batch.revision});
  assert.equal(restarted.batch.processed,0);
  assert.equal(restarted.batch.revision,3);
});
test('V6.33 revocation of scanned lesson invalidates snapshot and any approved course',async()=>{
  const r=ready();const {batch}=await batchProgress(r);
  await r.call(admin,'finishCourseBatch',{
    expectedRevision:batch.revision,expectedCourseRevision:0});
  const before=await r.call(student,'courseStatus');
  assert.equal(before.status,'approved');
  await r.call(admin,'revokeLesson',{expectedRevision:3,
    reason:'تم إلغاء التحقق بناء على مراجعة سجلات الدرس'});
  const after=await r.call(student,'courseStatus');
  assert.equal(after.status,'stale');
  assert.equal(after.allApproved,false);
  assert.equal((await r.call(admin,'batchStatus')).batch.status,'completed');
});
test('V6.33 enforces admin grants and session ownership across privileged users',async()=>{
  const r=ready();seedLarge(r);
  await assert.rejects(r.call(student,'startCourseBatch',{expectedRevision:0}),/permission_denied/);
  await assert.rejects(r.call(teacher,'startCourseBatch',{expectedRevision:0}),/permission_denied/);
  const started=await r.call(admin,'startCourseBatch',{expectedRevision:0});
  await assert.rejects(r.call(admin2,'advanceCourseBatch',{
    expectedRevision:started.batch.revision}),/completion_batch_owned_by_another_admin/);
  const grant=r.f.db.get(`${root}/academy_department_access/${T.accessKey('dept_1',admin.uid)}`);
  grant.rights=['view'];
  await assert.rejects(r.call(admin,'advanceCourseBatch',{
    expectedRevision:started.batch.revision}),/department_permission_denied/);
});
test('V6.33 batch state audit tampering blocks checkpoint replay',async()=>{
  const r=ready();seedLarge(r);
  const started=await r.call(admin,'startCourseBatch',{expectedRevision:0});
  const id=H.entryId('course','course_1',null,'cohort_1','enroll_1',student.uid);
  r.f.db.get(`${root}/academy_course_completion_batch_audit/${id}_r1`).digest='forged';
  await assert.rejects(r.call(admin,'batchStatus'),/completion_batch_audit_failed/);
  await assert.rejects(r.call(admin,'advanceCourseBatch',{
    expectedRevision:started.batch.revision}),/completion_batch_audit_failed/);
});
test('V6.33 direct approval remains blocked for large unbatched courses',async()=>{
  const r=ready();seedLarge(r);
  await assert.rejects(r.call(admin,'approveCourse',{expectedRevision:0}),
    /completion_lesson_count_requires_batching/);
  const summary=await r.call(student,'courseStatus');
  assert.equal(summary.lessonCount,null);
  assert.equal(summary.largeCourse,true);
  assert.equal(summary.allApproved,false);
});
test('V6.33 batch digest and epoch fields reject malformed persisted session',async()=>{
  const r=ready();seedLarge(r);
  await r.call(admin,'startCourseBatch',{expectedRevision:0});
  const id=H.entryId('course','course_1',null,'cohort_1','enroll_1',student.uid);
  r.f.db.get(`${root}/academy_course_completion_batch_states/${id}`).digest='bad';
  await assert.rejects(r.call(admin,'batchStatus'),/completion_batch_integrity_failed/);
  assert.throws(()=>Batch.advanceDigest('bad',{recordId:'lesson_1',revision:3}),
    /completion_batch_digest_invalid/);
});
test('V6.33 administrative session recovery is allowed only after the 24-hour lease expires',async()=>{
  const r=ready();seedLarge(r);
  const state=await r.call(admin,'startCourseBatch',{expectedRevision:0});
  const secondAdminStatus=await r.call(admin2,'batchStatus');
  assert.equal(secondAdminStatus.batch.manageable,false);
  assert.equal(secondAdminStatus.batch.expired,false);
  await assert.rejects(r.call(admin2,'startCourseBatch',{
    expectedRevision:state.batch.revision}),/completion_batch_owned_by_another_admin/);
  const id=H.entryId('course','course_1',null,'cohort_1','enroll_1',student.uid);
  const row=r.f.db.get(`${root}/academy_course_completion_batch_states/${id}`);
  row.expiresAt=Date.parse('2026-11-20T00:00:00Z');
  r.f.db.get(`${root}/academy_course_completion_batch_audit/${id}_r1`).digest=L.digest(row);
  const recovered=await r.call(admin2,'startCourseBatch',{
    expectedRevision:state.batch.revision});
  assert.equal(recovered.batch.revision,2);
  assert.equal(recovered.batch.manageable,true);
  assert.equal(recovered.batch.processed,0);
});
test('V6.33 a real lesson revocation during paging invalidates the existing batch before final approval',async()=>{
  const r=ready();seedLarge(r);
  const started=await r.call(admin,'startCourseBatch',{expectedRevision:0});
  const first=await r.call(admin,'advanceCourseBatch',{
    expectedRevision:started.batch.revision});
  assert.equal(first.batch.processed,20);
  await r.call(admin,'revokeLesson',{expectedRevision:3,
    reason:'سُحب اعتماد هذا الدرس لأسباب تحقق مثبتة'});
  await assert.rejects(r.call(admin,'advanceCourseBatch',{
    expectedRevision:first.batch.revision}),/completion_snapshot_stale_restart_required/);
  assert.equal((await r.call(admin,'batchStatus')).batch.processed,20);
});
test('V6.33 invalid epoch row is a hard error, never an implicit zero',async()=>{
  const r=ready();seedLarge(r);
  r.f.db.put(`${root}/academy_course_catalog_epochs/course_1`,{
    schemaVersion:1,institutionId:'another_inst',courseId:'course_1',
    recordId:'course_1',revision:4});
  await assert.rejects(r.call(admin,'startCourseBatch',{
    expectedRevision:0}),/completion_epoch_integrity_failed/);
});

test('V6.177 filtered inbox binds cursor filters and preserves old page contract',async()=>{
  const r=ready();await approvedOne(r);await r.call(admin,'approveCourse',{expectedRevision:0});
  const result=await inbox(r.f.db,student,'filteredPage',{status:'unread',eventType:'approveLesson'});
  assert.equal(result.pageSize,20);assert.equal(result.items.length,1);assert.equal(result.items[0].eventType,'approveLesson');
  await assert.rejects(inbox(r.f.db,student,'filteredPage',{status:'read',cursor:{id:'x',status:'unread',eventType:null}}),/invalid_learning_inbox_cursor/);
  await assert.rejects(inbox(r.f.db,student,'filteredPage',{eventType:'fake'}),/invalid_learning_inbox_filter/);
  assert.equal((await inbox(r.f.db,student,'page')).pageSize,10);
});
test('V6.177 batch reading is atomic and does not touch other owners or stale rows',async()=>{
  const r=ready();await approvedOne(r);const notices=(await inbox(r.f.db,student,'page')).items;
  const requests=notices.map(x=>({notificationId:x.notificationId,expectedRevision:x.revision}));
  await assert.rejects(inbox(r.f.db,student,'readMany',{items:[requests[0],{...requests[1],expectedRevision:999}]}),/revision_conflict/);
  assert.ok((await inbox(r.f.db,student,'page')).items.every(x=>x.status==='unread'));
  await assert.rejects(inbox(r.f.db,other,'readMany',{items:requests}),/learning_notification_integrity_failed/);
  await assert.rejects(inbox(r.f.db,student,'readMany',{items:[requests[0],requests[0]]}),/invalid_learning_inbox_batch/);
  const changed=await inbox(r.f.db,student,'readMany',{items:requests});assert.ok(changed.items.every(x=>x.status==='read'&&x.revision===2));
  assert.equal((await inbox(r.f.db,student,'filteredPage',{status:'unread'})).items.length,0);
  assert.equal((await inbox(r.f.db,student,'filteredPage',{status:'read'})).items.length,notices.length);
});
