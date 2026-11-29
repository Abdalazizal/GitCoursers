'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Q=require('../functions/academy_practice_quizzes_logic.cjs');
const {runPracticeQuiz}=require('../functions/academy_practice_quizzes_transaction.cjs');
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

const questions=[
  {prompt:'ما هي عاصمة اليمن؟',options:['عدن','صنعاء','تعز'],correctIndex:1},
  {prompt:'ما هو عدد الكواكب الثمانية؟',options:['سبعة','ثمانية','تسعة'],correctIndex:1},
];
const draft={lessonId:'lesson_1',quizId:task,title:'اختبار قصير للتدريب',
  description:'أنشطة قصيرة بعد الدرس',dueOn:'2026-12-31',
  maxAttempts:2,questions,expectedRevision:0};
async function publish(f){
  await f.call(teacher,'save',draft);
  await f.call(teacher,'submit',{quizId:task,expectedRevision:1});
  await f.call(admin,'approve',{quizId:task,expectedRevision:2});
}
const access={lessonId:'lesson_1',cohortId:'cohort_1'};
const attempt=(expectedRevision=0,expectedQuizRevision=3,choices=[1,0])=>({
  quizId:task,cohortId:'cohort_1',expectedRevision,expectedQuizRevision,choices});

test('quiz profile rejects invalid keys, duplicates and malformed answers',()=>{
  assert.equal(Q.profile(draft).questions.length,2);
  assert.throws(()=>Q.profile({...draft,questions:[questions[0]]}),/invalid_quiz_profile/);
  assert.throws(()=>Q.profile({...draft,questions:[{...questions[0],correctIndex:3},questions[1]]}),/invalid_quiz_question/);
  assert.throws(()=>Q.profile({...draft,questions:[{...questions[0],options:['same','same'],correctIndex:1},questions[1]]}),/invalid_quiz_question/);
  assert.throws(()=>Q.score([1],questions),/invalid_quiz_answers/);
  assert.throws(()=>Q.score([-1,1],questions),/invalid_quiz_answers/);
  assert.deepEqual(Q.score([1,0],questions),{correct:1,total:2,percentage:50});
});
test('independent delegated review publishes and does not leak answer keys',async()=>{
  const f=fixture();await f.call(teacher,'save',draft);
  await f.call(teacher,'submit',{quizId:task,expectedRevision:1});
  await assert.rejects(f.call(teacher,'approve',{quizId:task,expectedRevision:2}),/permission_denied/);
  await f.call(admin,'approve',{quizId:task,expectedRevision:2});
  const learner=await f.call(student,'directory',access);
  assert.equal(learner.items.length,1);
  assert.equal(learner.items[0].status,'published');
  assert.equal(learner.items[0].questions[0].options[1],'صنعاء');
  assert.equal('correctIndex' in learner.items[0].questions[0],false);
  assert.equal('correctIndex' in (await f.call(teacher,'directory',{lessonId:'lesson_1'})).items[0].questions[0],true);
  assert.equal(learner.scope,'formative_training_only_not_official');
});
test('enrollment and admission are checked before reading or submitting quizzes',async()=>{
  const f=fixture();await publish(f);
  await assert.rejects(f.call(other,'directory',access),/program_admission_required/);
  const m=f.db.get(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',student.uid)}`);
  m.active=false;
  await assert.rejects(f.call(student,'directory',access),/active_course_enrollment_required/);
  await assert.rejects(f.call(student,'attempt',attempt()),/active_course_enrollment_required/);
  m.active=true;
  const result=await f.call(student,'attempt',attempt());
  assert.equal(result.attempt.bestPercentage,50);
  assert.equal(result.attempt.count,1);
  assert.equal(result.attempt.history[0].percentage,50);
  assert.equal(result.attempt.enrollmentRecordId,undefined);
  assert.equal('grade' in result.attempt,false);
  assert.equal('officialResult' in result,false);
});
test('repeat attempt constrained and best score retained without official result',async()=>{
  const f=fixture();await publish(f);
  await f.call(student,'attempt',attempt());
  const r=await f.call(student,'attempt',attempt(1,3,[1,1]));
  assert.equal(r.attempt.bestPercentage,100);
  assert.equal(r.attempt.count,2);
  const own=(await f.call(student,'directory',access)).items[0];
  assert.equal(own.attempt.bestPercentage,100);
  await assert.rejects(f.call(student,'attempt',attempt(2)),/practice_attempt_limit/);
  await assert.rejects(f.call(student,'roster',{quizId:task}),/permission_denied/);
  const roster=await f.call(teacher,'roster',{quizId:task});
  assert.equal(roster.items[0].studentUid,student.uid);
  await assert.rejects(f.call(teacher2,'roster',{quizId:task}),/permission_denied/);
});
test('stale revisions, tampering and unauthorized reviewer fail closed',async()=>{
  const f=fixture();await f.call(teacher,'save',draft);
  await assert.rejects(f.call(teacher,'submit',{quizId:task,expectedRevision:2}),/revision_conflict/);
  await f.call(teacher,'submit',{quizId:task,expectedRevision:1});
  f.db.get(`${root}/academy_department_access/${T.accessKey('dept_1',admin.uid)}`).active=false;
  await assert.rejects(f.call(admin,'approve',{quizId:task,expectedRevision:2}),/department_permission_denied/);
  f.db.get(`${root}/academy_department_access/${T.accessKey('dept_1',admin.uid)}`).active=true;
  await f.call(admin,'approve',{quizId:task,expectedRevision:2});
  f.db.get(`${root}/academy_practice_quizzes/${task}`).questions[0].correctIndex=0;
  await assert.rejects(f.call(student,'directory',access),/practice_audit_integrity_failed/);
});
test('reject, revoke, due date and forbidden edits preserve established behavior',async()=>{
  const f=fixture();await f.call(teacher,'save',draft);
  await f.call(teacher,'submit',{quizId:task,expectedRevision:1});
  await f.call(admin,'reject',{quizId:task,expectedRevision:2,reason:'الأسئلة غير مناسبة للمستوى'});
  const listing=await f.call(student,'directory',access);assert.equal(listing.items.length,0);
  await f.call(teacher,'save',{...draft,expectedRevision:3});
  await f.call(teacher,'submit',{quizId:task,expectedRevision:4});
  await f.call(admin,'approve',{quizId:task,expectedRevision:5});
  await assert.rejects(f.call(student,'attempt',attempt(0,6), '2027-01-02'),/practice_deadline_passed/);
  await assert.rejects(f.call(teacher,'save',{...draft,expectedRevision:6}),/quiz_edit_locked/);
  await f.call(admin,'revoke',{quizId:task,expectedRevision:6,reason:'تم تعليق هذا الاختبار التدريبي'});
  await assert.rejects(f.call(student,'attempt',attempt(0,7)),/practice_not_published/);
});
test('server aborts do not create attempts or audit rows',async()=>{
  const f=fixture();await publish(f);f.db.abort=true;
  await assert.rejects(f.call(student,'attempt',attempt()),/transaction_aborted/);
  assert.equal([...f.db.docs.keys()].filter(x=>x.includes('academy_practice_attempts')).length,0);
});

test('concurrent attempts with same revision do not double-count',async()=>{
  const f=fixture();await publish(f);
  const settled=await Promise.allSettled([
    f.call(student,'attempt',attempt()),f.call(student,'attempt',attempt()),
  ]);
  assert.equal(settled.filter(s=>s.status==='fulfilled').length,1);
  assert.equal(settled.filter(s=>s.status==='rejected').length,1);
  assert.equal((await f.call(student,'directory',access)).items[0].attempt.count,1);
});
test('a second staff member cannot submit or alter another author draft',async()=>{
  const f=fixture();await f.call(teacher,'save',draft);
  await assert.rejects(f.call(admin,'submit',{quizId:task,expectedRevision:1}),/permission_denied/);
  await assert.rejects(f.call(admin,'save',{...draft,expectedRevision:1}),/quiz_edit_locked/);
});
test('attempt receipt tampering fails closed before allowing another attempt',async()=>{
  const f=fixture();await publish(f);
  await f.call(student,'attempt',attempt());
  const path=`${root}/academy_practice_attempts/${Q.attemptId(task,student.uid)}`;
  f.db.get(path).history[0].choices=[0,0];
  await assert.rejects(f.call(student,'attempt',attempt(1)),/practice_audit_integrity_failed/);
});

test('V6.156 actual quiz attempt creates only one wallet receipt across retries',async()=>{
 const f=fixture();await publish(f);const before=structuredClone(f.db.docs);f.db.abort=true;
 await assert.rejects(f.call(student,'attempt',attempt()),/transaction_aborted/);assert.deepEqual(f.db.docs,before);f.db.abort=false;
 await f.call(student,'attempt',attempt());await f.call(student,'attempt',attempt(1,3,[1,1]));
 const entries=[...f.db.docs].filter(([path])=>path.includes('/academy_participation_wallets/'));assert.equal(entries.length,2);const head=entries.find(([path])=>!path.includes('/events/'))[1];assert.equal(head.points,10);assert.equal(head.quizCount,1);assert.equal(head.revision,1);
});
