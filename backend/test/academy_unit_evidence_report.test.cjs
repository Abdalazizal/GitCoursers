'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_training_assignments_logic.cjs');
const T=require('../functions/academy_training_assignments_transaction.cjs');
const P=require('../functions/academy_practice_quizzes_transaction.cjs');
const Q=require('../functions/academy_practice_quizzes_logic.cjs');
const C=require('../functions/academy_course_progress_transaction.cjs');
const comp=require('../functions/academy_lesson_completion_transaction.cjs');
const H=require('../functions/academy_lesson_completion_logic.cjs');
const inst='academy_inst',base=`institutions/${inst}`;
const admin={uid:'admin_a',token:{institutionId:inst,role:'admin',email_verified:true}};
const student={uid:'learner_a',token:{institutionId:inst,role:'student',email_verified:true}};
C.courseAncestry=async()=>({course:{recordId:'course_1',revision:5,
  outline:[{id:'unit_1',title:'الوحدة الأولى'}]}});
C.staffAccess=async()=>{};
comp.employeeProof=async()=>({enrollmentRecordId:'enroll_1'});
const E=require('../functions/academy_unit_evidence_report.cjs');
const R=require('../functions/academy_unit_reports.cjs');
const hw='hw_'+('a'.repeat(22)),qz='qz_'+('b'.repeat(22));
class Query{
  constructor(db,path,filters=[],cursor=null,n=Infinity){Object.assign(this,{db,path,filters,cursor,n,isQuery:true});}
  where(f,o,v){return new Query(this.db,this.path,[...this.filters,{f,o,v}],this.cursor,this.n);}
  orderBy(){return this;}
  startAfter(cursor){return new Query(this.db,this.path,this.filters,cursor,this.n);}
  limit(n){return new Query(this.db,this.path,this.filters,this.cursor,n);}
}
class DB{
  constructor(){this.docs=new Map();this.seed();}
  doc(path){const db=this;return {path,id:path.split('/').at(-1),collection:name=>db.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id}`),where:(f,o,v)=>new Query(this,path).where(f,o,v)};}
  put(key,row){this.docs.set(`${base}/${key}`,structuredClone(row));}
  get(key){return this.docs.get(`${base}/${key}`);}
  snap(path){const row=this.docs.get(path);return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};}
  query(q){const docs=[...this.docs.entries()].filter(([path,row])=>
    path.startsWith(`${q.path}/`)&&!path.slice(q.path.length+1).includes('/')&&
    q.filters.every(({f,o,v})=>o==='=='&&row[f]===v)&&
    (!q.cursor||path.split('/').at(-1)>q.cursor)).sort((a,b)=>a[0].localeCompare(b[0]))
    .slice(0,q.n).map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
    return {docs,size:docs.length};}
  async runTransaction(fn){return fn({get:async ref=>ref.isQuery?this.query(ref):this.snap(ref.path)});}
  seed(){
    this.put('academy_catalog/lesson_1',{recordId:'lesson_1',institutionId:inst,
      parentId:'course_1',type:'lesson',unitId:'unit_1',status:'published',revision:3,
      durationSeconds:200,sequence:1});
    const assignment={institutionId:inst,assignmentId:hw,lessonId:'lesson_1',
      title:'تدريب الوحدة',instructions:'وصف نشاط تعليمي موثق لمراجعة الطلاب',
      dueOn:'',maxAttempts:2,status:'published',revision:2,ownerUid:'teacher_a'};
    this.put(`academy_training_assignments/${hw}`,assignment);
    this.receipt('academy_training_assignment_audit',hw,assignment);
    const sid=L.submissionId(hw,student.uid);
    const submission={institutionId:inst,submissionId:sid,assignmentId:hw,
      studentUid:student.uid,cohortId:'cohort_1',enrollmentRecordId:'enroll_1',
      lessonId:'lesson_1',status:'submitted',revision:1,attempts:1,
      answerText:'إجابة سرية',evidenceUrl:'',submittedOn:'2026-11-19',feedback:null};
    this.put(`academy_training_submissions/${sid}`,submission);
    this.receipt('academy_training_submission_audit',sid,submission);
    const quiz={institutionId:inst,quizId:qz,lessonId:'lesson_1',
      title:'تدريب قصير',description:'',maxAttempts:2,dueOn:'',status:'published',
      revision:2,ownerUid:'teacher_a',questions:[
        {prompt:'السؤال الأول طويل',options:['واحد','اثنان'],correctIndex:1},
        {prompt:'السؤال الثاني طويل',options:['واحد','اثنان'],correctIndex:0},
      ]};
    this.put(`academy_practice_quizzes/${qz}`,quiz);
    this.receipt('academy_practice_quiz_audit',qz,quiz);
    const aid=Q.attemptId(qz,student.uid);
    const attempt={institutionId:inst,attemptId:aid,quizId:qz,lessonId:'lesson_1',
      studentUid:student.uid,cohortId:'cohort_1',enrollmentRecordId:'enroll_1',
      revision:1,count:1,bestPercentage:50,history:[
        {number:1,choices:[1,1],correct:1,total:2,percentage:50,submittedOn:'2026-11-20'},
      ]};
    this.put(`academy_practice_attempts/${aid}`,attempt);
    this.receipt('academy_practice_attempt_audit',aid,attempt);
    const id=H.entryId('lesson','course_1','lesson_1','cohort_1','enroll_1',student.uid);
    const completion={recordId:id,kind:'lesson',institutionId:inst,
      courseId:'course_1',lessonId:'lesson_1',studentUid:student.uid,
      cohortId:'cohort_1',enrollmentRecordId:'enroll_1',
      lessonRevision:3,courseRevision:5,status:'approved',revision:3,
      requestedOn:'2026-11-15',completedOn:'2026-11-20'};
    this.put(`academy_lesson_completions/${id}`,completion);
    this.receipt('academy_lesson_completion_audit',id,completion);
  }
  receipt(coll,id,row){this.put(`${coll}/${id}_r${row.revision}`,{
    recordId:id,revision:row.revision,digest:L.digest(row)});}
}
const args=(db,extra={})=>({db,auth:admin,input:{institutionId:inst,courseId:'course_1',
  cohortId:'cohort_1',unitId:'unit_1',...extra}});
test('formative filters reject forged categories and statuses',()=>{
  assert.deepEqual(E.validate({kind:'quizzes',status:'attempted'}),{kind:'quizzes',filter:'attempted'});
  assert.throws(()=>E.validate({kind:'quizzes',status:'reviewed'}),/invalid_unit_evidence_status/);
  assert.throws(()=>E.validate({kind:'official_grades'}),/invalid_unit_evidence_kind/);
});
test('published workload counts real audited activities, never answers',async()=>{
  const db=new DB();const r=await E.runUnitCatalogAnalytics(args(db));
  assert.equal(r.items.length,1);
  assert.deepEqual([r.summary.publishedLessons,r.summary.publishedAssignments,
    r.summary.publishedQuizzes,r.summary.plannedSeconds],[1,1,1,200]);
  assert.equal(JSON.stringify(r).includes('correctIndex'),false);
  assert.equal(JSON.stringify(r).includes('learner_a'),false);
});
test('student cannot request institutional formative evidence',async()=>{
  const db=new DB();await assert.rejects(E.runUnitEvidence({...args(db),auth:student,
    input:{...args(db).input,kind:'assignments'}}),/permission_denied/);
});
test('assignment evidence is audit verified and excludes answer text and identity',async()=>{
  const db=new DB();const r=await E.runUnitEvidence(args(db,{kind:'assignments'}));
  assert.equal(r.items.length,1);
  assert.equal(r.items[0].status,'submitted');assert.equal(r.summary.assignmentEvidence,1);
  assert.equal(JSON.stringify(r).includes('إجابة سرية'),false);
  assert.equal(JSON.stringify(r).includes(student.uid),false);
});
test('quiz evidence publishes only best FORMATIVE practice percent, not answer keys',async()=>{
  const db=new DB();const r=await E.runUnitEvidence(args(db,{kind:'quizzes'}));
  assert.equal(r.items.length,1);assert.equal(r.items[0].bestPracticePercent,50);
  assert.equal(r.summary.practicePercentCount,1);
  assert.equal(JSON.stringify(r).includes('correctIndex'),false);
  assert.equal(JSON.stringify(r).includes('choices'),false);
});
test('damaged receipt fails closed before the report includes the row',async()=>{
  const db=new DB();db.get(`academy_training_submission_audit/${L.submissionId(hw,student.uid)}_r1`).digest='x';
  await assert.rejects(E.runUnitEvidence(args(db,{kind:'assignments'})),/training_audit_integrity_failed/);
});
test('wrong enrollment is excluded from the current formative population',async()=>{
  const db=new DB();const submission=db.get(`academy_training_submissions/${L.submissionId(hw,student.uid)}`);
  submission.enrollmentRecordId='enroll_old';
  db.receipt('academy_training_submission_audit',submission.submissionId,submission);
  const r=await E.runUnitEvidence(args(db,{kind:'assignments'}));
  assert.equal(r.items.length,0);
});
test('decision report supports date, lesson and freshness filters without PII',async()=>{
  const db=new DB();const r=await R.runUnitReport(args(db,{
    status:'approved',freshness:'current',fromOn:'2026-11-18',toOn:'2026-11-22',
    lessonId:'lesson_1'}));
  assert.equal(r.items.length,1);assert.equal(r.items[0].current,true);
  assert.equal(JSON.stringify(r).includes(student.uid),false);
  const none=await R.runUnitReport(args(db,{status:'approved',freshness:'stale'}));
  assert.equal(none.items.length,0);
  const before=await R.runUnitReport(args(db,{fromOn:'2026-11-21'}));
  assert.equal(before.items.length,0);
});
test('invalid date window and invalid status are rejected before reading data',async()=>{
  const db=new DB();
  await assert.rejects(R.runUnitReport(args(db,{fromOn:'2026-02-30'})),/invalid_unit_report_window/);
  await assert.rejects(R.runUnitReport(args(db,{freshness:'active'})),/invalid_unit_report_freshness/);
  await assert.rejects(R.runUnitReport(args(db,{status:'grades'})),/invalid_unit_report_status/);
});
