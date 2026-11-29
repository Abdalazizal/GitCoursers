'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const G=require('../functions/academy_competencies_logic.cjs');
const T=require('../functions/academy_competencies_transaction.cjs');
const D=require('../functions/academy_department_enterprise_transaction.cjs');
const L=require('../functions/academy_training_assignments_logic.cjs');
const inst='academy_inst',root=`institutions/${inst}`;
const auth=(uid,role)=>({uid,token:{role,institutionId:inst,email_verified:true}});
const teacher=auth('teacher_a','teacher'),admin=auth('admin_b','admin'),
  badAdmin=auth('admin_ungranted','admin'),student=auth('student_a','student'),
  outsider=auth('other_teacher','teacher');
const quizId='qz_ABCDEFGHIJKLMNOPQRSTUV';
class Query{
  constructor(path,filters=[],cursor=null,n=Infinity){Object.assign(this,{path,filters,cursor,n,isQuery:true});}
  where(field,op,value){return new Query(this.path,[...this.filters,{field,op,value}],this.cursor,this.n);}
  orderBy(field){if(field!=='__name__')throw Error('bad_order');return this;}
  startAfter(value){return new Query(this.path,this.filters,value,this.n);}
  limit(n){return new Query(this.path,this.filters,this.cursor,n);}
}
class DB{
  constructor(){this.docs=new Map();this.seed();this.abort=false;}
  collection(path){return {doc:id=>this.doc(`${path}/${id}`),
    where:(field,op,value)=>new Query(path).where(field,op,value)};}
  doc(path){return {path,id:path.split('/').at(-1),collection:name=>this.collection(`${path}/${name}`)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  get(path){return this.docs.get(path);}
  snap(path){const row=this.get(path);return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};}
  query(q){const docs=[...this.docs.entries()].filter(([path,data])=>
    path.startsWith(`${q.path}/`)&&!path.slice(q.path.length+1).includes('/')&&
    q.filters.every(f=>f.op==='=='?data[f.field]===f.value:
      f.op==='array-contains'&&Array.isArray(data[f.field])&&data[f.field].includes(f.value))&&
    (!q.cursor||path.split('/').at(-1)>q.cursor))
    .sort((a,b)=>a[0].localeCompare(b[0])).slice(0,q.n)
    .map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
    return {docs,size:docs.length};}
  async runTransaction(fn){const writes=[];
    const tx={get:async r=>r.isQuery?this.query(r):this.snap(r.path),
      create:(r,row)=>writes.push(['create',r.path,row]),
      set:(r,row,options={})=>writes.push(['set',r.path,row,options.merge===true]),
      update:(r,row)=>writes.push(['update',r.path,row])};
    const result=await fn(tx);if(this.abort)throw Error('aborted');
    for(const [action,path] of writes)if(action==='create'&&this.docs.has(path))throw Error('duplicate');
    for(const [action,path,row,merge] of writes)this.put(path,action==='update'?{...this.docs.get(path),...row}:
      action==='set'&&merge?{...this.docs.get(path),...row}:row);
    return result;
  }
  seed(){
    const row=(id,type,parentId,extra={})=>this.put(`${root}/academy_catalog/${id}`,{
      recordId:id,institutionId:inst,type,parentId,status:'published',revision:3,...extra});
    row('field_1','field',null);row('dept_1','department','field_1');
    row('spec_1','discipline','field_1',{departmentId:'dept_1'});
    row('track_1','track','spec_1');row('program_1','program','track_1');
    row('course_1','course','program_1',{lastEditorUid:teacher.uid,
      outline:[{id:'unit_1',title:'أساسيات',outcome:'تعلم',durationSeconds:400}]});
    row('lesson_1','lesson','course_1',{title:'الدرس الأول',unitId:'unit_1',sequence:1,
      durationSeconds:100,prerequisites:[],contentBlocks:[{kind:'text',title:'محتوى',body:'درس'}]});
    this.put(`${root}/academy_department_access/${D.accessKey('dept_1',admin.uid)}`,
      {departmentId:'dept_1',userUid:admin.uid,active:true,rights:['view','edit','approve']});
    const quiz={institutionId:inst,quizId,lessonId:'lesson_1',
      title:'اختبار تحصيلي تدريبي',description:'',maxAttempts:2,dueOn:'',
      questions:[{prompt:'ما العدد الموجب للمعادلة 1؟',options:['1','2'],correctIndex:0},
        {prompt:'ما العدد الموجب للمعادلة 2؟',options:['2','3'],correctIndex:0}],
      status:'published',revision:3,ownerUid:teacher.uid,reviewerUid:admin.uid};
    this.put(`${root}/academy_practice_quizzes/${quizId}`,quiz);
    this.put(`${root}/academy_practice_quiz_audit/${quizId}_r3`,{
      recordId:quizId,revision:3,digest:L.digest(quiz),actorUid:admin.uid});
  }
}
const profile=(extra={})=>({kind:'skill',domain:'الرياضيات',title:'حل المعادلات',
  description:'وصف كفاءة تعليمية',outcomes:['حل المعادلة'],
  rubric:[{id:'reason',title:'التفسير',weight:40,description:'الدقة'},
    {id:'work',title:'التطبيق',weight:60,description:'إجراء صحيح'}],
  levels:[{title:'مبتدئ',threshold:40},{title:'متقن',threshold:100}],
  lessonIds:['lesson_1'],quizIds:[quizId],prerequisiteIds:[],
  minimumEvidence:1,passingScore:70,...extra});
const input=(action,id='skill_1',extra={})=>({action,institutionId:inst,courseId:'course_1',
  competencyId:id,...extra});
const run=(db,who,action,id='skill_1',extra={})=>T.run({db,auth:who,
  input:input(action,id,extra),serverTimestamp:()=>12345});
const path=id=>`${root}/academy_competencies/${id}`;
const receipt=(id,r)=>`${root}/academy_competency_receipts/${id}_r${r}`;
async function staged(db,id='skill_1'){
  await run(db,teacher,'save',id,{expectedRevision:0,profile:profile()});
  await run(db,teacher,'submit',id,{expectedRevision:1});
}
test('teacher saves, submits, independent admin publishes; receipt verifies all states',async()=>{
  const db=new DB();await staged(db);
  assert.equal(db.get(path('skill_1')).status,'submitted');
  await assert.rejects(run(db,teacher,'approve','skill_1',{expectedRevision:2}),/permission_denied/);
  await run(db,admin,'approve','skill_1',{expectedRevision:2});
  assert.equal(db.get(path('skill_1')).status,'published');
  assert.equal(db.get(receipt('skill_1',3)).digest,G.digest(db.get(path('skill_1'))));
  assert.equal((await run(db,admin,'list')).items[0].status,'published');
});
test('stale revision, edit published, unauthorized teacher and student list fail',async()=>{
  const db=new DB();await run(db,teacher,'save','skill_1',{expectedRevision:0,profile:profile()});
  await assert.rejects(run(db,teacher,'save','skill_1',{expectedRevision:0,profile:profile()}),/revision_conflict/);
  for(const who of [outsider,student,badAdmin])await assert.rejects(
    run(db,who,'list'),/permission_denied|department_permission_denied/);
  await run(db,teacher,'submit','skill_1',{expectedRevision:1});
  await run(db,admin,'approve','skill_1',{expectedRevision:2});
  await assert.rejects(run(db,teacher,'save','skill_1',{expectedRevision:3,profile:profile()}),/competency_edit_locked/);
});
test('published linkage requires published local lesson and audited formative quiz',async()=>{
  const db=new DB();await run(db,teacher,'save','skill_1',{expectedRevision:0,profile:profile()});
  db.get(`${root}/academy_practice_quiz_audit/${quizId}_r3`).digest='tampered';
  await assert.rejects(run(db,teacher,'submit','skill_1',{expectedRevision:1}),/practice_audit_integrity_failed/);
  assert.equal(db.get(path('skill_1')).status,'draft');
  db.get(`${root}/academy_practice_quiz_audit/${quizId}_r3`).digest=L.digest(db.get(`${root}/academy_practice_quizzes/${quizId}`));
  db.get(`${root}/academy_catalog/lesson_1`).status='draft';
  await assert.rejects(run(db,teacher,'submit','skill_1',{expectedRevision:1}),/competency_lesson_not_published/);
});
test('tampered current skill cannot be listed or decided without matching immutable receipt',async()=>{
  const db=new DB();await staged(db);
  db.get(path('skill_1')).passingScore=1;
  await assert.rejects(run(db,admin,'approve','skill_1',{expectedRevision:2}),/competency_receipt_failed/);
  await assert.rejects(run(db,teacher,'list'),/competency_receipt_failed/);
});
test('one course can paginate 43 skills without claiming those page metrics are full totals',async()=>{
  const db=new DB();for(let i=0;i<43;i++){
    const id=`s_${String(i).padStart(3,'0')}`;
    await run(db,teacher,'save',id,{expectedRevision:0,profile:profile()});
  }
  const ids=[];let cursor=null,pages=0;
  do{const r=await T.run({db,auth:teacher,input:{institutionId:inst,courseId:'course_1',action:'list',
      cursor},serverTimestamp:()=>12345});
    ids.push(...r.items.map(x=>x.id));pages++;cursor=r.nextCursor;
    assert.match(r.scope,/page_not_all_course_totals/);
  }while(cursor);
  assert.equal(ids.length,43);assert.equal(new Set(ids).size,43);assert.equal(pages,3);
});
test('retirement must be proposed by owner and independently approved',async()=>{
  const db=new DB();await staged(db);await run(db,admin,'approve','skill_1',{expectedRevision:2});
  await run(db,teacher,'retirePropose','skill_1',{expectedRevision:3});
  assert.equal(db.get(path('skill_1')).status,'published');
  assert.equal(db.get(path('skill_1')).retirementPendingByUid,teacher.uid);
  await assert.rejects(run(db,teacher,'retireDecide','skill_1',{expectedRevision:4,accept:true}),/permission_denied/);
  await run(db,admin,'retireDecide','skill_1',{expectedRevision:4,accept:true});
  assert.equal(db.get(path('skill_1')).status,'retired');
});
test('admin approval is withdrawn immediately when department grant revoked',async()=>{
  const db=new DB();await staged(db);
  db.get(`${root}/academy_department_access/${D.accessKey('dept_1',admin.uid)}`).active=false;
  await assert.rejects(run(db,admin,'approve','skill_1',{expectedRevision:2}),/department_permission_denied/);
  assert.equal(db.get(path('skill_1')).status,'submitted');
});
test('publish rejects draft lacking linked evidence, even if it is a structurally valid draft',async()=>{
  const db=new DB();await run(db,teacher,'save','skill_1',{
    expectedRevision:0,profile:profile({lessonIds:[],quizIds:[]})});
  await assert.rejects(run(db,teacher,'submit','skill_1',{expectedRevision:1}),/competency_evidence_not_ready/);
});
test('rejecting competency records reviewer and requires meaningful reason',async()=>{
  const db=new DB();await staged(db);
  await assert.rejects(run(db,admin,'reject','skill_1',{expectedRevision:2,reason:'no'}),/decision_reason_required/);
  await run(db,admin,'reject','skill_1',{expectedRevision:2,reason:'يحتاج إلى مخرجات واضحة'});
  assert.equal(db.get(path('skill_1')).status,'rejected');
});
function addEnrollment(db){
  const DLogic=require('../functions/academy_department_enterprise_logic.cjs');
  const Admission=require('../functions/academy_program_admissions_logic.cjs');
  const quiz=require('../functions/academy_practice_quizzes_logic.cjs');
  const app={institutionId:inst,programId:'program_1',studentUid:student.uid,
    status:'admitted',revision:1,requestedOn:'2026-10-01',
    lastActorUid:'admin_b',lastReason:null};
  db.put(`${root}/academy_program_admissions/program_1/applications/${student.uid}`,app);
  db.put(`${root}/academy_program_admissions/program_1/audit/${student.uid}_r1`,{
    recordId:student.uid,revision:1,digest:Admission.digest(app)});
  const common={institutionId:inst,departmentId:'dept_1',revision:1};
  const record=(id,type,current)=>{
    const row={...common,recordId:id,type,current};
    db.put(`${root}/academy_department_records/${id}`,row);
    db.put(`${root}/academy_department_audit/${id}_r1`,{
      recordId:id,institutionId:inst,departmentId:'dept_1',revision:1,
      digest:DLogic.digestState(row)});
  };
  record('term_1','term',{active:true,startDate:'2026-01-01',endDate:'2026-12-31'});
  record('cohort_1','cohort',{active:true,trackId:'track_1',
    specializationId:'spec_1',termId:'term_1'});
  record('enrol_1','enrollment',{active:true,studentUid:student.uid,
    cohortId:'cohort_1',enrolledOn:'2026-09-01'});
  db.put(`${root}/academy_department_memberships/${DLogic.enrollmentKey('dept_1','cohort_1',student.uid)}`,{
    active:true,departmentId:'dept_1',cohortId:'cohort_1',
    studentUid:student.uid,recordId:'enrol_1'});
  const attemptId=quiz.attemptId(quizId,student.uid);
  const attempt={institutionId:inst,attemptId,quizId,studentUid:student.uid,
    cohortId:'cohort_1',enrollmentRecordId:'enrol_1',revision:1,count:1,
    history:[{number:1,choices:[0,0],correct:2,total:2,percentage:100}],
    bestPercentage:100};
  db.put(`${root}/academy_practice_attempts/${attemptId}`,attempt);
  db.put(`${root}/academy_practice_attempt_audit/${attemptId}_r1`,{
    recordId:attemptId,revision:1,digest:L.digest(attempt)});
}
test('student mastery requires admission, verified enrollment and audited quiz attempt',async()=>{
  const db=new DB();await staged(db);await run(db,admin,'approve','skill_1',{expectedRevision:2});
  addEnrollment(db);
  const view=await run(db,student,'studentMatrix','unused',{cohortId:'cohort_1'});
  assert.equal(view.items.length,1);
  assert.equal(view.items[0].mastered,true);
  assert.equal(view.items[0].score,100);
  assert.match(view.scope,/formative/);
  db.get(`${root}/academy_department_memberships/${require('../functions/academy_department_enterprise_logic.cjs').enrollmentKey('dept_1','cohort_1',student.uid)}`).active=false;
  await assert.rejects(run(db,student,'studentMatrix','unused',{cohortId:'cohort_1'}),/active_course_enrollment_required/);
});
test('hidden published lesson prevents student from discovering its skill',async()=>{
  const db=new DB();await staged(db);await run(db,admin,'approve','skill_1',{expectedRevision:2});
  addEnrollment(db);
  db.get(`${root}/academy_catalog/lesson_1`).lessonVisibility={mode:'hidden'};
  const result=await run(db,student,'studentMatrix','unused',{cohortId:'cohort_1'});
  assert.deepEqual(result.items,[]);
});
test('tampered quiz attempt receipt stops learner matrix rather than trusting forged mastery',async()=>{
  const db=new DB();await staged(db);await run(db,admin,'approve','skill_1',{expectedRevision:2});
  addEnrollment(db);
  const quiz=require('../functions/academy_practice_quizzes_logic.cjs');
  const attemptId=quiz.attemptId(quizId,student.uid);
  db.get(`${root}/academy_practice_attempt_audit/${attemptId}_r1`).digest='forged';
  await assert.rejects(run(db,student,'studentMatrix','unused',{cohortId:'cohort_1'}),/practice_audit_integrity_failed/);
});
test('clone a published skill to a separate draft without modifying the published source',async()=>{
  const db=new DB();await staged(db);await run(db,admin,'approve','skill_1',{expectedRevision:2});
  const created=await run(db,teacher,'clone','skill_1',{
    expectedRevision:3,newCompetencyId:'skill_copy'});
  assert.equal(created.status,'draft');
  assert.equal(db.get(path('skill_copy')).ownerUid,teacher.uid);
  assert.equal(db.get(path('skill_1')).status,'published');
  assert.equal(db.get(path('skill_copy')).revision,1);
  await assert.rejects(run(db,teacher,'clone','skill_1',{
    expectedRevision:3,newCompetencyId:'skill_copy'}),/clone_target_exists/);
});
test('audited history identifies revisions with a stored immutable snapshot',async()=>{
  const db=new DB();await staged(db);await run(db,admin,'approve','skill_1',{expectedRevision:2});
  const events=await run(db,admin,'history','skill_1');
  assert.deepEqual(events.items.map(e=>e.action),['approve','submit','save']);
  assert.match(events.scope,/snapshots_only_for_new_revisions/);
  assert.equal(events.items.every(e=>e.hasSnapshot===true),true);
  assert.equal(events.nextBeforeRevision,null);
});
test('retirement refuses published dependents even with unrelated drafts preceding them',async()=>{
  const db=new DB();await staged(db);await run(db,admin,'approve','skill_1',{expectedRevision:2});
  await run(db,teacher,'save','dep_1',{expectedRevision:0,profile:profile({
    title:'مهارة تابعة',prerequisiteIds:['skill_1']})});
  await run(db,teacher,'submit','dep_1',{expectedRevision:1});
  await run(db,admin,'approve','dep_1',{expectedRevision:2});
  await run(db,teacher,'retirePropose','skill_1',{expectedRevision:3});
  await assert.rejects(run(db,admin,'retireDecide','skill_1',{expectedRevision:4,accept:true}),
    /competency_has_dependents/);
  assert.equal(db.get(path('skill_1')).status,'published');
});
