'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Q=require('../functions/academy_practice_quizzes_logic.cjs');
const {runLearningActivity}=require('../functions/academy_learning_activity_transaction.cjs');
const {runPracticeQuiz}=require('../functions/academy_practice_quizzes_transaction.cjs');
const {runTraining}=require('../functions/academy_training_assignments_transaction.cjs');
const {buildActivity}=require('../functions/academy_learning_activity_logic.cjs');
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
class DB {
  constructor(){this.docs=new Map();this.counter=0;this.abort=false;this.queue=Promise.resolve();}
  doc(path){return {path,id:path.split('/').at(-1),collection:name=>this.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id||`auto_${++this.counter}`}`),
    where:(field,op,value)=>({limit:n=>({query:true,path,field,op,value,n})})};}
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
  const call=(uid,action,data={},day='2026-11-20')=>runPracticeQuiz({db,auth:uid,
    input:{institutionId:I,action,...data},
    now:()=>new Date(`${day}T12:00:00Z`),serverTimestamp:()=>'<now>'});
  const recordPath=`${root}/academy_training_assignments/${task}`;
  const submissionPath=`${root}/academy_training_submissions/${Q.attemptId(task,student.uid)}`;
  return {db,call,recordPath,submissionPath};
}


const lessonId='lesson_1';
const quizId='qz_0123456789ABCDEFGHIJKL';
const assignmentId='hw_ABCDEFGHIJKLMNOPQRSTUV';
const questions=[
  {prompt:'ما العاصمة الرسمية لليمن؟',options:['صنعاء','عدن'],correctIndex:0},
  {prompt:'كم عدد الكواكب؟',options:['سبعة','ثمانية'],correctIndex:1},
];
const activity=(fixture,person=student,extra={})=>runLearningActivity({db:fixture.db,
  auth:person,input:{institutionId:I,action:'lesson',lessonId,
    cohortId:'cohort_1',...extra}});
const training=(fixture,actor,action,extra={})=>runTraining({db:fixture.db,
  auth:actor,input:{institutionId:I,action,...extra},serverTimestamp:()=>'<now>'});
const quiz=(fixture,actor,action,extra={})=>fixture.call(actor,action,extra);
async function publish(f){
  await training(f,teacher,'save',{lessonId,assignmentId,title:'مهمة مفاهيم الدرس',
    instructions:'اكتب شرحًا واضحًا لهذا الدرس التدريبي',dueOn:'',
    maxAttempts:2,expectedRevision:0});
  await training(f,teacher,'submit',{assignmentId,expectedRevision:1});
  await training(f,admin,'approve',{assignmentId,expectedRevision:2});
  await quiz(f,teacher,'save',{quizId,lessonId,title:'تقييم مفاهيم الدرس',
    description:'تقييم تكويني',maxAttempts:2,dueOn:'',questions,expectedRevision:0});
  await quiz(f,teacher,'submit',{quizId,expectedRevision:1});
  await quiz(f,admin,'approve',{quizId,expectedRevision:2});
}

test('empty activity never invents completion or scores',async()=>{
  const f=fixture();const result=await activity(f);
  assert.equal(result.enrollmentVerified,true);
  assert.equal(result.lessonId,lessonId);
  assert.equal(result.metrics.totalPublishedActivities,0);
  assert.equal(result.metrics.participationPercent,null);
  assert.equal(result.metrics.averageBestPracticePercent,null);
  assert.equal(result.scope,'formative_activity_only_not_attendance_completion_grades_or_certificates');
});
test('published assignments and quizzes count as outstanding, without answer keys',async()=>{
  const f=fixture();await publish(f);
  const result=await activity(f);
  assert.deepEqual(result.metrics,{
    publishedAssignments:1,submittedAssignments:0,returnedAssignments:0,
    reviewedAssignments:0,publishedQuizzes:1,attemptedQuizzes:0,
    totalPublishedActivities:2,participatedActivities:0,participationPercent:0,
    averageBestPracticePercent:null});
  assert.equal(result.nextSteps.length,2);
  assert.equal('correctIndex' in result.quizzes[0],false);
  assert.doesNotMatch(JSON.stringify(result),/correctIndex|answerText|officialResult/);
});
test('legitimate assignment answer and quiz attempt produce verified activity only',async()=>{
  const f=fixture();await publish(f);
  await training(f,student,'answer',{assignmentId,cohortId:'cohort_1',
    answerText:'شرحت الأفكار المطلوبة',expectedAssignmentRevision:3,expectedRevision:0});
  await quiz(f,student,'attempt',{quizId,cohortId:'cohort_1',
    expectedQuizRevision:3,expectedRevision:0,choices:[0,0]});
  let report=await activity(f);
  assert.equal(report.metrics.participationPercent,100);
  assert.equal(report.metrics.averageBestPracticePercent,50);
  assert.equal(report.metrics.submittedAssignments,1);
  assert.equal(report.metrics.attemptedQuizzes,1);
  assert.deepEqual(report.nextSteps,[]);
  assert.doesNotMatch(JSON.stringify(report),/answerText|correctIndex|studentUid/);
  await training(f,teacher,'feedback',{assignmentId,studentUid:student.uid,
    expectedRevision:1,decision:'return',feedback:'أعد شرح الموضوع بصورة أوضح'});
  report=await activity(f);
  assert.equal(report.metrics.returnedAssignments,1);
  assert.equal(report.nextSteps[0].reason,'needs_revision');
});
test('student admission, verified independent enrollment, and role restrictions fail closed',async()=>{
  const f=fixture();await publish(f);
  await assert.rejects(activity(f,admin),/permission_denied/);
  await assert.rejects(activity(f,teacher),/permission_denied/);
  await assert.rejects(activity(f,other),/program_admission_required/);
  const key=D.enrollmentKey('dept_1','cohort_1',student.uid);
  const enrollment=f.db.get(`${root}/academy_department_memberships/${key}`);
  enrollment.active=false;
  await assert.rejects(activity(f),/active_course_enrollment_required/);
  enrollment.active=true;
  await assert.rejects(activity(f,student,{lessonId:'lesson_draft'}),/training_ancestor_not_published/);
  await assert.rejects(activity(f,student,{action:'course'}),/invalid_activity_request/);
});
test('audit tampering stops summaries, not only mutations',async()=>{
  const f=fixture();await publish(f);
  f.db.get(`${root}/academy_training_assignments/${assignmentId}`).title='عبث';
  await assert.rejects(activity(f),/training_audit_integrity_failed/);
  const g=fixture();await publish(g);
  g.db.get(`${root}/academy_practice_quizzes/${quizId}`).questions[0].correctIndex=1;
  await assert.rejects(activity(g),/practice_audit_integrity_failed/);
});
test('revoke excludes no-longer-published activities',async()=>{
  const f=fixture();await publish(f);
  await training(f,admin,'revoke',{assignmentId,expectedRevision:3,
    reason:'إيقاف مؤسسي لأسباب تربوية معتمدة'});
  await quiz(f,admin,'revoke',{quizId,expectedRevision:3,
    reason:'إيقاف مؤسسي لأسباب تربوية معتمدة'});
  const report=await activity(f);
  assert.equal(report.metrics.totalPublishedActivities,0);
});
test('pure model refuses forged states and clamps voluntary metrics',()=>{
  assert.throws(()=>buildActivity([{id:'a',title:'a',status:'hacked',attempts:0}],[]),
    /activity_item_integrity_failed/);
  assert.throws(()=>buildActivity([{id:'a',title:'a',status:'not_started',attempts:0},
    {id:'a',title:'a',status:'not_started',attempts:0}],[]),/activity_item_integrity_failed/);
  assert.throws(()=>buildActivity([],Array.from({length:26},(_,i)=>({
    id:`quiz${i}`,title:'Q',status:'not_started',attempts:0,bestPercentage:0}))),
    /activity_items_limit/);
  const report=buildActivity([{id:'t',title:'واجب',status:'reviewed',attempts:1}],
    [{id:'q',title:'اختبار',status:'attempted',attempts:2,bestPercentage:66}]);
  assert.equal(report.metrics.participationPercent,100);
  assert.equal(report.metrics.reviewedAssignments,1);
  assert.equal(report.metrics.averageBestPracticePercent,66);
  assert.equal('officialGrades' in report.metrics,false);
});

test('activity recorded under a different enrollment is excluded from current cohort',async()=>{
  const f=fixture();await publish(f);
  await training(f,student,'answer',{assignmentId,cohortId:'cohort_1',
    answerText:'شرح أصلي للنشاط',expectedAssignmentRevision:3,expectedRevision:0});
  await quiz(f,student,'attempt',{quizId,cohortId:'cohort_1',
    expectedQuizRevision:3,expectedRevision:0,choices:[0,1]});
  const sId=L.submissionId(assignmentId,student.uid);
  const entry=f.db.get(`${root}/academy_training_submissions/${sId}`);
  entry.enrollmentRecordId='enroll_previous';
  f.db.get(`${root}/academy_training_submission_audit/${sId}_r1`).digest=L.digest(entry);
  const qId=Q.attemptId(quizId,student.uid);
  const quizEntry=f.db.get(`${root}/academy_practice_attempts/${qId}`);
  quizEntry.enrollmentRecordId='enroll_previous';
  f.db.get(`${root}/academy_practice_attempt_audit/${qId}_r1`).digest=L.digest(quizEntry);
  const data=await activity(f);
  assert.equal(data.metrics.participatedActivities,0);
  assert.equal(data.metrics.averageBestPracticePercent,null);
  assert.equal(data.assignments[0].status,'not_started');
  assert.equal(data.quizzes[0].status,'not_started');
});
