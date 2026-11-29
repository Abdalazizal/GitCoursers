'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_training_assignments_logic.cjs');
const {runTraining}=require('../functions/academy_training_assignments_transaction.cjs');
const P=require('../functions/academy_program_admissions_logic.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const I='school_01',root=`institutions/${I}`;
const task='hw_0123456789ABCDEFGHIJKL';
const actor=(uid,role)=>({uid,token:{institutionId:I,role,email_verified:true}});
const teacher=actor('teacher_01','teacher'),admin=actor('admin_01','admin'),
  student=actor('student_01','student'),other=actor('other_01','student'),
  teacher2=actor('teacher_02','teacher'),admin2=actor('admin_02','admin');
class DB {
  constructor(){this.docs=new Map();this.counter=0;this.abort=false;this.queue=Promise.resolve();}
  doc(path){return {path,id:path.split('/').at(-1),collection:name=>this.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id||`auto_${++this.counter}`}`),
    where:(field,op,value)=>({orderBy(){return this;},startAfter(){return this;},
      limit:n=>({query:true,path,field,op,value,n})})};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  get(path){return this.docs.get(path);}
  async runTransaction(cb){
    const run=this.queue.then(async()=>{
      const writes=[];
      const tx={get:async ref=>{
        if(ref.query){const items=[...this.docs.entries()].filter(([path,row])=>
          path.startsWith(ref.path+'/')&&!path.slice(ref.path.length+1).includes('/')&&
          (ref.op==='=='&&row[ref.field]===ref.value)).slice(0,ref.n);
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
  for(const uid of ['admin_01','admin_02'])db.put(
    `${root}/academy_department_access/${T.accessKey('dept_1',uid)}`,
    {departmentId:'dept_1',userUid:uid,active:true,rights:['view','approve']});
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
  const call=(uid,action,data={},day='2026-11-20')=>runTraining({db,auth:uid,
    input:{institutionId:I,action,...data},
    now:()=>new Date(`${day}T12:00:00Z`),serverTimestamp:()=>'<now>'});
  const recordPath=`${root}/academy_training_assignments/${task}`;
  const submissionPath=`${root}/academy_training_submissions/${L.submissionId(task,student.uid)}`;
  return {db,call,recordPath,submissionPath};
}
const draft={lessonId:'lesson_1',assignmentId:task,title:'نشاط تطبيقي',
  instructions:'أجب عن النشاط مع شرح خطوات الحل بتفصيل',
  dueOn:'2026-12-21',maxAttempts:2,expectedRevision:0};
async function publish(f){
  await f.call(teacher,'save',draft);
  await f.call(teacher,'submit',{assignmentId:task,expectedRevision:1});
  await f.call(admin,'approve',{assignmentId:task,expectedRevision:2});
}
const authStudent={lessonId:'lesson_1',cohortId:'cohort_1'};
const answer=(expectedRevision=0,expectedAssignmentRevision=3)=>({
  assignmentId:task,cohortId:'cohort_1',expectedAssignmentRevision,expectedRevision,
  answerText:'هذا تسليم تدريبي مفصل يشرح الحل وخطواته.',evidenceUrl:''});

test('author drafts -> submits -> independent delegated admin publishes, with audit for each revision',async()=>{
  const f=fixture();
  assert.deepEqual(await f.call(teacher,'save',draft),{status:'draft',revision:1});
  await f.call(teacher,'submit',{assignmentId:task,expectedRevision:1});
  assert.equal((await f.call(teacher,'directory',{lessonId:'lesson_1'})).items[0].status,'submitted');
  await assert.rejects(f.call(teacher,'approve',{assignmentId:task,expectedRevision:2}),/permission_denied/);
  await f.call(admin,'approve',{assignmentId:task,expectedRevision:2});
  assert.equal(f.db.get(f.recordPath).status,'published');
  assert.equal((await f.call(student,'directory',authStudent)).items.length,1);
  assert.equal(f.db.get(`${root}/academy_training_assignment_audit/${task}_r3`).revision,3);
});
test('student answering requires independent verified academic enrollment and admission',async()=>{
  const f=fixture();await publish(f);
  await assert.rejects(f.call(other,'directory',authStudent),/program_admission_required/);
  f.db.get(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',student.uid)}`).active=false;
  await assert.rejects(f.call(student,'answer',answer()),/active_course_enrollment_required/);
  f.db.get(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',student.uid)}`).active=true;
  const result=await f.call(student,'answer',answer());
  assert.equal(result.submission.status,'submitted');
  assert.equal(result.submission.enrollmentRecordId,undefined);
  assert.equal(f.db.get(f.submissionPath).enrollmentRecordId,'enroll_1');
});
test('submission is private, reviewer returns once and teacher closes without official grade',async()=>{
  const f=fixture();await publish(f);
  await f.call(student,'answer',answer());
  await assert.rejects(f.call(student,'roster',{assignmentId:task}),/permission_denied/);
  await assert.rejects(f.call(teacher2,'roster',{assignmentId:task}),/permission_denied/);
  const roster=await f.call(teacher,'roster',{assignmentId:task});
  assert.equal(roster.items.length,1);
  assert.equal(roster.items[0].studentUid,student.uid);
  assert.equal(roster.items[0].answerText,answer().answerText);
  const returnRow=await f.call(teacher,'feedback',{assignmentId:task,
    studentUid:student.uid,expectedRevision:1,
    decision:'return',feedback:'أعد المحاولة مع توضيح الفرضيات'});
  assert.equal(returnRow.submission.status,'returned');
  await f.call(student,'answer',answer(2));
  await f.call(teacher,'feedback',{assignmentId:task,studentUid:student.uid,
    expectedRevision:3,decision:'reviewed',feedback:'تم الاطلاع على التطبيق العملي'});
  const own=(await f.call(student,'directory',authStudent)).items[0];
  assert.equal(own.submission.status,'reviewed');
  assert.equal(own.submission.attempts,2);
  assert.equal('officialScore' in own.submission,false);
  assert.equal('grade' in own.submission,false);
  await assert.rejects(f.call(student,'answer',answer(4)),/training_answer_locked/);
});
test('tampered audit, stale revision and wrong reviewer grant all fail closed',async()=>{
  const f=fixture();await f.call(teacher,'save',draft);
  await assert.rejects(f.call(teacher,'submit',{assignmentId:task,expectedRevision:2}),/revision_conflict/);
  await f.call(teacher,'submit',{assignmentId:task,expectedRevision:1});
  await assert.rejects(f.call(admin2,'approve',{assignmentId:task,expectedRevision:1}),/revision_conflict/);
  f.db.get(`${root}/academy_department_access/${T.accessKey('dept_1',admin.uid)}`).active=false;
  await assert.rejects(f.call(admin,'approve',{assignmentId:task,expectedRevision:2}),/department_permission_denied/);
  f.db.get(`${root}/academy_department_access/${T.accessKey('dept_1',admin.uid)}`).active=true;
  f.db.get(f.recordPath).title='tampered';
  await assert.rejects(f.call(admin,'approve',{assignmentId:task,expectedRevision:2}),/training_audit_integrity_failed/);
});
test('deadline, attempt count, invalid URLs, separation of duties and revoked assignment',async()=>{
  const f=fixture();
  await assert.rejects(f.call(teacher,'save',{...draft,dueOn:'2026-02-30'}),/invalid_training_date/);
  await assert.rejects(f.call(teacher,'save',{...draft,maxAttempts:5}),/invalid_training_assignment/);
  await f.call(teacher,'save',draft);
  await f.call(teacher,'submit',{assignmentId:task,expectedRevision:1});
  f.db.put(`${root}/academy_department_access/${T.accessKey('dept_1',teacher.uid)}`,
    {departmentId:'dept_1',userUid:teacher.uid,active:true,rights:['view','approve']});
  await assert.rejects(f.call({...admin,uid:teacher.uid},'approve',{
    assignmentId:task,expectedRevision:2}),/separation_of_duties/);
  await f.call(admin,'approve',{assignmentId:task,expectedRevision:2});
  await assert.rejects(f.call(student,'answer',{...answer(),answerText:'',evidenceUrl:'http://example.org'}),
    /invalid_training_answer/);
  await assert.rejects(f.call(student,'answer',answer(), '2026-12-22'),/training_deadline_passed/);
  await f.call(admin,'revoke',{assignmentId:task,expectedRevision:3,
    reason:'سحب الواجب بسبب وجود محتوى غير صحيح'});
  await assert.rejects(f.call(student,'answer',answer(0,4)),/training_not_published/);
});
test('no approval when lesson or an ancestor unpublished, or course outline mismatched',async()=>{
  const f=fixture();await f.call(teacher,'save',draft);
  await f.call(teacher,'submit',{assignmentId:task,expectedRevision:1});
  f.db.get(`${root}/academy_catalog/program_1`).status='draft';
  await assert.rejects(f.call(admin,'approve',{assignmentId:task,expectedRevision:2}),
    /training_ancestor_not_published/);
  f.db.get(`${root}/academy_catalog/program_1`).status='published';
  f.db.get(`${root}/academy_catalog/course_1`).outline=[];
  await assert.rejects(f.call(admin,'approve',{assignmentId:task,expectedRevision:2}),
    /training_lesson_unit_invalid/);
});
test('transaction rollback leaves no half-saved task or audit',async()=>{
  const f=fixture();f.db.abort=true;
  await assert.rejects(f.call(teacher,'save',draft),/transaction_aborted/);
  assert.equal(f.db.get(f.recordPath),undefined);
  assert.equal(f.db.get(`${root}/academy_training_assignment_audit/${task}_r1`),undefined);
});
test('feedback cannot promise a retry when all attempts are consumed',async()=>{
  const f=fixture();await publish(f);await f.call(student,'answer',answer());
  await f.call(teacher,'feedback',{assignmentId:task,studentUid:student.uid,
    expectedRevision:1,decision:'return',feedback:'أكمل عرض خطوات الحل بوضوح'});
  await f.call(student,'answer',answer(2));
  await assert.rejects(f.call(teacher,'feedback',{assignmentId:task,
    studentUid:student.uid,expectedRevision:3,decision:'return',
    feedback:'أحتاج محاولة إضافية'}),/training_attempt_limit/);
});
test('students do not see drafts, and other teachers cannot enumerate assignments',async()=>{
  const f=fixture();await f.call(teacher,'save',draft);
  assert.equal((await f.call(student,'directory',authStudent)).items.length,0);
  await assert.rejects(f.call(teacher2,'directory',{lessonId:'lesson_1'}),/permission_denied/);
  await assert.rejects(f.call(other,'answer',answer()),/training_not_published/);
});
test('learner admission revocation and tampered enrollment audit block even reading own tasks',async()=>{
  const f=fixture();await publish(f);
  const key=`${root}/academy_program_admissions/program_1/applications/${student.uid}`;
  f.db.get(key).status='revoked';
  await assert.rejects(f.call(student,'directory',authStudent),/program_admission_required/);
  f.db.get(key).status='admitted';
  f.db.get(`${root}/academy_department_audit/enroll_1_r3`).digest='modified';
  await assert.rejects(f.call(student,'directory',authStudent),/course_record_audit_failed/);
});
test('different institution, unverified email and students cannot author or review',async()=>{
  const f=fixture();
  await assert.rejects(f.call({...teacher,token:{...teacher.token,email_verified:false}},'save',draft),
    /permission_denied/);
  await assert.rejects(f.call({...admin,token:{...admin.token,institutionId:'school_02'}},'save',draft),
    /permission_denied/);
  await assert.rejects(f.call(student,'save',draft),/permission_denied/);
  await assert.rejects(f.call(student,'approve',{assignmentId:task,expectedRevision:1}),
    /training_assignment_integrity_failed/);
});
test('no student submission ever writes official SIS or exam results',async()=>{
  const f=fixture();await publish(f);await f.call(student,'answer',answer());
  const paths=[...f.db.docs.keys()];
  assert.ok(paths.some(path=>path.includes('academy_training_submissions/')));
  for(const name of ['academy_official_results/','academy_department_memberships/',
    'academy_exam_attempts/','verified_academy_evidence/']){
    if(name==='academy_department_memberships/')continue; // seeded registration
    assert.ok(!paths.some(path=>path.includes(name)),`unexpected ${name}`);
  }
  assert.equal(f.db.get(f.submissionPath).status,'submitted');
});
test('resubmission rejects stale submission revision and tampered answer',async()=>{
  const f=fixture();await publish(f);await f.call(student,'answer',answer());
  await f.call(teacher,'feedback',{assignmentId:task,studentUid:student.uid,
    expectedRevision:1,decision:'return',feedback:'ارجع إلى المفاهيم ووضح الخطوات'});
  await assert.rejects(f.call(student,'answer',answer(1)),/revision_conflict/);
  f.db.get(f.submissionPath).answerText='tampered';
  await assert.rejects(f.call(student,'answer',answer(2)),/training_audit_integrity_failed/);
});

test('live Firebase identity and custom claims must match the bearer token',()=>{
  const user={uid:teacher.uid,disabled:false,emailVerified:true,
    customClaims:{institutionId:I,role:'teacher'}};
  assert.equal(L.assertTrustedIdentity(user,teacher,I),'teacher');
  assert.throws(()=>L.assertTrustedIdentity({...user,disabled:true},teacher,I),/permission_denied/);
  assert.throws(()=>L.assertTrustedIdentity({...user,emailVerified:false},teacher,I),/permission_denied/);
  assert.throws(()=>L.assertTrustedIdentity({...user,customClaims:{institutionId:I,role:'admin'}},
    teacher,I),/permission_denied/);
});


test('V6.31 training feedback creates a private audit-backed student notice in the same transaction',async()=>{
  const f=fixture();await publish(f);await f.call(student,'answer',answer());
  await f.call(teacher,'feedback',{assignmentId:task,studentUid:student.uid,
    expectedRevision:1,decision:'return',feedback:'يرجى توضيح التحليل مع مزيد من الأمثلة'});
  const docs=[...f.db.docs.entries()].filter(([key])=>
    key.startsWith(`${root}/academy_learning_notifications/`));
  assert.equal(docs.length,1);
  const [path,row]=docs[0];
  assert.equal(row.recipientUid,student.uid);
  assert.equal(row.eventType,'trainingFeedbackReturned');
  assert.equal(row.status,'unread');
  assert.equal(row.courseId,'course_1');
  assert.equal('answerText' in row,false);
  const {digest}=require('../functions/academy_learning_notice_digest.cjs');
  const receipt=f.db.get(`${root}/academy_learning_notification_audit/${row.notificationId}_r1`);
  assert.equal(receipt.digest,digest(row));
  assert.equal(receipt.actorUid,teacher.uid);
  assert.equal(path.endsWith(row.notificationId),true);
});
test('V6.31 failed feedback never creates a notification for an unsubmitted answer',async()=>{
  const f=fixture();await publish(f);
  await assert.rejects(f.call(teacher,'feedback',{assignmentId:task,
    studentUid:student.uid,expectedRevision:1,decision:'reviewed',
    feedback:'مراجعة لم تتم'}),/training_feedback_not_submitted/);
  assert.equal([...f.db.docs.keys()].some(key=>
    key.startsWith(`${root}/academy_learning_notifications/`)),false);
});

// V6.32: opt-in course-work reminders use the existing independent admission
// and academic enrolment proofs, and cannot create duplicate inbox messages.
const Reminders=require('../functions/academy_training_reminders_transaction.cjs');
const ReminderLogic=require('../functions/academy_training_reminders_logic.cjs');
const InboxTransaction=require('../functions/academy_learning_inbox_transaction.cjs');
const reminder=(f,who,action,data={},day='2026-12-18')=>
  Reminders.runTrainingReminder({db:f.db,auth:who,
    input:{institutionId:I,action,assignmentId:task,cohortId:'cohort_1',...data},
    now:()=>new Date(day+'T10:00:00Z'),serverTimestamp:()=>'<now>'});
function dueRef(f){
  const id=ReminderLogic.subscriptionId(I,task,'cohort_1',student.uid);
  const institution=f.db.doc(root);
  institution.parent={id:'institutions'};
  return {path:`${root}/academy_training_reminder_subscriptions/${id}`,id,
    parent:{id:'academy_training_reminder_subscriptions',parent:institution}};
}
const studentUser={uid:student.uid,disabled:false,emailVerified:true,
  customClaims:{institutionId:I,role:'student'}};
const deliver=(f,opts={})=>Reminders.processDueReminder({db:f.db,ref:dueRef(f),
  user:opts.user===undefined?studentUser:opts.user,
  now:()=>new Date((opts.day||'2026-12-20')+'T12:00:00Z'),
  serverTimestamp:()=>'<now>'});

test('V6.32 due date is derived as exact prior UTC day; impossible and blank dates denied',()=>{
  assert.equal(ReminderLogic.remindOn('2026-12-21'),'2026-12-20');
  assert.equal(ReminderLogic.remindOn('2027-01-01'),'2026-12-31');
  assert.equal(ReminderLogic.remindOn('2024-03-01'),'2024-02-29');
  assert.throws(()=>ReminderLogic.remindOn(''),/no_due_date/);
  assert.throws(()=>ReminderLogic.remindOn('2026-02-30'),/invalid_training_date/);
});
test('V6.32 student controls private reminder; unrelated roles and stale writes denied',async()=>{
  const f=fixture();await publish(f);
  assert.equal((await reminder(f,student,'status')).item,null);
  await assert.rejects(reminder(f,teacher,'subscribe',{expectedRevision:0}),/permission_denied/);
  await assert.rejects(reminder(f,student,'subscribe',{expectedRevision:3}),/revision_conflict/);
  const started=await reminder(f,student,'subscribe',{expectedRevision:0});
  assert.equal(started.item.status,'armed');assert.equal(started.item.remindOn,'2026-12-20');
  assert.equal(started.item.revision,1);
  assert.equal((await reminder(f,student,'status')).item.assignmentId,task);
  await assert.rejects(reminder(f,student,'subscribe',{expectedRevision:1}),/already_subscribed/);
  await assert.rejects(reminder(f,other,'unsubscribe',{expectedRevision:1}),/revision_conflict/);
  const stopped=await reminder(f,student,'unsubscribe',{expectedRevision:1});
  assert.equal(stopped.item.status,'cancelled');
  assert.equal((await reminder(f,student,'subscribe',{expectedRevision:2})).item.revision,3);
});
test('V6.32 due tick creates exactly one audited, non-official private inbox notification',async()=>{
  const f=fixture();await publish(f);
  await reminder(f,student,'subscribe',{expectedRevision:0});
  assert.equal(await deliver(f,{day:'2026-12-19'}),'not_due');
  assert.equal(await deliver(f),'delivered');
  assert.equal(await deliver(f),'not_due');
  const inbox=await InboxTransaction.runLearningInbox({db:f.db,auth:student,
    input:{institutionId:I,action:'page'},now:()=>new Date('2026-12-20T11:00:00Z'),
    serverTimestamp:()=>'<now>'});
  assert.equal(inbox.items.length,1);
  assert.equal(inbox.items[0].eventType,'trainingDueSoon');
  assert.equal(inbox.items[0].assignmentId,task);
  assert.equal(inbox.items[0].dueOn,'2026-12-21');
  assert.doesNotMatch(JSON.stringify(inbox),/answerText|feedback|grade|certificate/);
  assert.equal((await InboxTransaction.runLearningInbox({db:f.db,auth:other,
    input:{institutionId:I,action:'page'}})).items.length,0);
  const id=inbox.items[0].notificationId;
  assert.equal(f.db.get(`${root}/academy_learning_notification_audit/${id}_r1`).action,'create');
});
test('V6.32 scheduler skips delivered, disabled accounts, submitted homework and revoked enrolments',async()=>{
  const f=fixture();await publish(f);
  await reminder(f,student,'subscribe',{expectedRevision:0});
  assert.equal(await deliver(f,{user:{...studentUser,disabled:true}}),'skipped');
  assert.equal((await reminder(f,student,'status')).item.status,'skipped');
  const f2=fixture();await publish(f2);
  await reminder(f2,student,'subscribe',{expectedRevision:0});
  await f2.call(student,'answer',answer(), '2026-12-19');
  assert.equal(await deliver(f2),'skipped');
  const f3=fixture();await publish(f3);
  await reminder(f3,student,'subscribe',{expectedRevision:0});
  f3.db.get(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',student.uid)}`).active=false;
  assert.equal(await deliver(f3),'skipped');
  assert.equal((await InboxTransaction.runLearningInbox({db:f3.db,auth:student,
    input:{institutionId:I,action:'page'}})).items.length,0);
});
test('V6.32 revoked published assignment, expired deadline or changed assignment cannot notify',async()=>{
  const f=fixture();await publish(f);
  await reminder(f,student,'subscribe',{expectedRevision:0});
  await f.call(admin,'revoke',{assignmentId:task,expectedRevision:3,
    reason:'سحب النشر بعد مراجعة المحتوى'},'2026-12-19');
  assert.equal(await deliver(f),'skipped');
  const f2=fixture();await publish(f2);
  await reminder(f2,student,'subscribe',{expectedRevision:0});
  assert.equal(await deliver(f2,{day:'2026-12-22'}),'skipped');
});
test('V6.32 forged subscription audit or altered stored binding blocks delivery',async()=>{
  const f=fixture();await publish(f);
  await reminder(f,student,'subscribe',{expectedRevision:0});
  const ref=dueRef(f);
  f.db.get(`${root}/academy_training_reminder_audit/${ref.id}_r1`).digest='bad';
  await assert.rejects(deliver(f),/training_reminder_audit_failed/);
  const f2=fixture();await publish(f2);
  await reminder(f2,student,'subscribe',{expectedRevision:0});
  f2.db.get(dueRef(f2).path).cohortId='forged';
  await assert.rejects(deliver(f2),/training_reminder_integrity_failed/);
});
test('V6.32 subscriber must be enrolled and no reminder after deadline or submitted work',async()=>{
  const f=fixture();await publish(f);
  await assert.rejects(reminder(f,other,'subscribe',{expectedRevision:0}),/program_admission_required/);
  await assert.rejects(reminder(f,student,'subscribe',{expectedRevision:0},'2026-12-21'),/not_eligible/);
  await f.call(student,'answer',answer(),'2026-12-19');
  await assert.rejects(reminder(f,student,'subscribe',{expectedRevision:0}),/not_eligible/);
});
test('V6.32 scheduled query is bounded and suppresses duplicate results on rerun',async()=>{
  const f=fixture();await publish(f);
  await reminder(f,student,'subscribe',{expectedRevision:0});
  let groupName=null,limitValue=null,conditions=[];
  f.db.collectionGroup=name=>{
    groupName=name;
    const q={where(field,op,value){conditions.push([field,op,value]);return this;},
      orderBy(){return this;},limit(n){limitValue=n;return this;},
      async get(){return {docs:[{ref:dueRef(f),data:()=>f.db.get(dueRef(f).path)}]}}};
    return q;
  };
  const opts={db:f.db,fetchUser:async uid=>uid===student.uid?studentUser:null,
    now:()=>new Date('2026-12-20T12:00:00Z'),serverTimestamp:()=>'<now>'};
  const first=await Reminders.runDueReminders(opts);
  assert.deepEqual(first,{processed:1,delivered:1,skipped:0,failed:0});
  assert.equal(groupName,'academy_training_reminder_subscriptions');
  assert.equal(limitValue,20);
  assert.equal(conditions.some(x=>x[0]==='remindOn'&&x[1]==='<='),true);
  const second=await Reminders.runDueReminders(opts);
  assert.equal(second.delivered,0);
  assert.equal(second.failed,0);
  await assert.rejects(Reminders.runDueReminders({...opts,limit:100}),/invalid_training_reminder_limit/);
});

test('V6.156 actual assignment submission creates exactly one wallet receipt and rolls back with evidence',async()=>{
 const f=fixture();await publish(f);const before=structuredClone(f.db.docs);f.db.abort=true;
 await assert.rejects(f.call(student,'answer',answer()),/transaction_aborted/);assert.deepEqual(f.db.docs,before);f.db.abort=false;
 await f.call(student,'answer',answer());await f.call(teacher,'feedback',{assignmentId:task,studentUid:student.uid,expectedRevision:1,decision:'return',feedback:'أكمل عرض خطوات الحل بوضوح'});await f.call(student,'answer',answer(2));
 const entries=[...f.db.docs].filter(([path])=>path.includes('/academy_participation_wallets/'));assert.equal(entries.length,2);const head=entries.find(([path])=>!path.includes('/events/'))[1];assert.equal(head.points,10);assert.equal(head.assignmentCount,1);assert.equal(head.revision,1);
});
