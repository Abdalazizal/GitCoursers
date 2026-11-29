'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const G=require('../functions/academy_competencies_logic.cjs');
const T=require('../functions/academy_competencies_transaction.cjs');
const D=require('../functions/academy_department_enterprise_transaction.cjs');
const L=require('../functions/academy_training_assignments_logic.cjs');
const A=require('../functions/academy_competency_rubric_transaction.cjs');
const R=require('../functions/academy_competency_rubric_logic.cjs');
const Q=require('../functions/academy_practice_quizzes_logic.cjs');
const Proof=require('../functions/academy_lesson_completion_transaction.cjs');
const Prereq=require('../functions/academy_unit_prerequisites.cjs');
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

const profile=(extra={})=>({kind:'competency',domain:'الرياضيات',title:'حل المعادلات',
  description:'حل المسائل مع تفسير الخطوات',outcomes:['تفسير عملية حل المعادلة'],
  rubric:[{id:'reason',title:'التفسير',weight:40,description:'صحة التعليل'},
    {id:'work',title:'التطبيق',weight:60,description:'التطبيق الصحيح'}],
  levels:[{title:'مبتدئ',threshold:40},{title:'متقن',threshold:100}],
  lessonIds:['lesson_1'],quizIds:[quizId],prerequisiteIds:[],minimumEvidence:1,passingScore:70,...extra});
const common={institutionId:inst,courseId:'course_1',competencyId:'skill_1'};
async function boot(db){
  await T.run({db,auth:teacher,input:{...common,action:'save',expectedRevision:0,profile:profile()},serverTimestamp:()=>100});
  await T.run({db,auth:teacher,input:{...common,action:'submit',expectedRevision:1},serverTimestamp:()=>100});
  await T.run({db,auth:admin,input:{...common,action:'approve',expectedRevision:2},serverTimestamp:()=>100});
}
const call=(db,who,action,params={})=>A.run({db,auth:who,
  input:{...common,action,cohortId:'cohort_1',studentUid:student.uid,cycle:1,...params},
  serverTimestamp:()=>100,now:()=>new Date('2026-11-22T12:00:00Z')});
function attempt(db){
  const id=Q.attemptId(quizId,student.uid),row={institutionId:inst,attemptId:id,quizId,
    studentUid:student.uid,cohortId:'cohort_1',enrollmentRecordId:'enroll_1',
    revision:1,count:1,history:[{number:1,choices:[0,0],correct:2,total:2,percentage:100}],
    bestPercentage:100};
  db.put(`${root}/academy_practice_attempts/${id}`,row);
  db.put(`${root}/academy_practice_attempt_audit/${id}_r1`,{
    recordId:id,revision:1,digest:L.digest(row)});
}
const criteria=[{criterionId:'reason',score:85,evidenceQuizId:quizId,
  feedback:'منطق الحل صحيح مع شرح مميز'},
  {criterionId:'work',score:95,evidenceQuizId:quizId,
    feedback:'تنفيذ الخطوات واضح ودقيق للغاية'}];
const originalProof=Proof.employeeProof, originalPrereq=Prereq.assertLessonUnlocked;
// The membership interface and prerequisite gate are replaced ONLY in this
// focused unit fixture; other tests exercise those services with their own DB.
Proof.employeeProof=async()=>({enrollmentRecordId:'enroll_1'});
Prereq.assertLessonUnlocked=async()=>true;
process.on('exit',()=>{Proof.employeeProof=originalProof;Prereq.assertLessonUnlocked=originalPrereq;});

test('version snapshots compare and restore as new draft, not overwrite approved skill',async()=>{
 const db=new DB();await boot(db);
 const v=await T.run({db,auth:admin,input:{...common,action:'versionDetail',sourceRevision:1},serverTimestamp:()=>100});
 assert.equal(v.item.status,'draft');
 const d=await T.run({db,auth:admin,input:{...common,action:'versionCompare',sourceRevision:1,compareRevision:3},serverTimestamp:()=>100});
 assert.equal(d.changes.some(x=>x.field==='status'),true);
 const result=await T.run({db,auth:teacher,input:{...common,action:'restoreVersion',sourceRevision:1,
   expectedRevision:3,newCompetencyId:'skill_restored'},serverTimestamp:()=>100});
 assert.equal(result.status,'draft');
 assert.equal(db.get(`${root}/academy_competencies/skill_1`).status,'published');
 assert.equal(db.get(`${root}/academy_competencies/skill_restored`).restoredFromRevision,1);
 assert.equal(db.get(`${root}/academy_competency_versions/skill_restored_r1`).body.status,'draft');
});
test('snapshot tampering fails closed and restoration requires a new ID',async()=>{
 const db=new DB();await boot(db);
 db.get(`${root}/academy_competency_versions/skill_1_r1`).body.title='altered';
 await assert.rejects(T.run({db,auth:admin,input:{...common,action:'versionDetail',sourceRevision:1},serverTimestamp:()=>100}),/snapshot_integrity_failed/);
 await assert.rejects(T.run({db,auth:teacher,input:{...common,action:'restoreVersion',sourceRevision:2,
   expectedRevision:3,newCompetencyId:'skill_1'},serverTimestamp:()=>100}),/restore_requires_new_draft_id/);
});
test('historical revision without a snapshot never claims recoverability',async()=>{
 const db=new DB();await boot(db);
 db.docs.delete(`${root}/academy_competency_versions/skill_1_r1`);
 await assert.rejects(T.run({db,auth:admin,input:{...common,action:'versionDetail',sourceRevision:1},serverTimestamp:()=>100}),/snapshot_integrity_failed/);
});
test('criterion scores require every rubric criterion, verified quiz attempt and an authorized teacher',async()=>{
 const db=new DB();await boot(db);
 await assert.rejects(call(db,teacher,'rubricSave',{expectedRevision:0,criteria,
   feedback:'هذا التقييم يستند إلى أدلة موثقة'}),/rubric_verified_evidence_required/);
 attempt(db);
 await assert.rejects(call(db,outsider,'rubricSave',{expectedRevision:0,criteria,
   feedback:'هذا التقييم يستند إلى أدلة موثقة'}),/permission_denied/);
 await assert.rejects(call(db,teacher,'rubricSave',{expectedRevision:0,criteria:criteria.slice(0,1),
   feedback:'هذا التقييم يستند إلى أدلة موثقة'}),/invalid_rubric_assessment/);
 const r=await call(db,teacher,'rubricSave',{expectedRevision:0,criteria,
   feedback:'هذا التقييم يستند إلى أدلة موثقة'});
 assert.equal(r.status,'draft');assert.equal(r.score,null);
});
test('rubric workflow independently approves actual weighted score and rejects stale revisions',async()=>{
 const db=new DB();await boot(db);attempt(db);
 const save=await call(db,teacher,'rubricSave',{expectedRevision:0,criteria,
   feedback:'أظهر الطالب قدرة جيدة على شرح خطوات الحل'});
 assert.equal(save.score,null);
 await call(db,teacher,'rubricSubmit',{expectedRevision:1});
 await assert.rejects(call(db,teacher,'rubricApprove',{expectedRevision:2}),/permission_denied/);
 const approved=await call(db,admin,'rubricApprove',{expectedRevision:2});
 assert.equal(approved.score,91);assert.equal(approved.status,'approved');
 const info=await call(db,admin,'rubricDetail');assert.equal(info.item.criteria.length,2);
 const listing=await call(db,admin,'rubricList');assert.equal(listing.items.length,1);
 assert.match(listing.scope,/not_cohort_mastery_rate/);
 await assert.rejects(call(db,teacher,'rubricSubmit',{expectedRevision:3}),/rubric_transition_invalid/);
});
test('tampered assessment, forged quiz evidence, and changed evidence block approval',async()=>{
 const db=new DB();await boot(db);attempt(db);
 const saved=await call(db,teacher,'rubricSave',{expectedRevision:0,criteria,
   feedback:'تقييم مدعوم بنتيجة الاختبار التكويني'});
 const path=`${root}/academy_competency_rubric_assessments/${saved.assessmentId}`;
 db.get(path).score=1;
 await assert.rejects(call(db,teacher,'rubricSubmit',{expectedRevision:1}),/rubric_assessment_receipt_failed/);
 db.get(path).score=91;
 await call(db,teacher,'rubricSubmit',{expectedRevision:1});
 const id=Q.attemptId(quizId,student.uid);
 db.get(`${root}/academy_practice_attempts/${id}`).bestPercentage=0;
 await assert.rejects(call(db,admin,'rubricApprove',{expectedRevision:2}),/practice_attempt_integrity_failed/);
});

test('student cannot read another learner rubric even when enrolled in the same cohort',async()=>{
 const db=new DB();await boot(db);attempt(db);
 await assert.rejects(call(db,student,'rubricDetail',{studentUid:'another_student'}),
   /permission_denied/);
});
test('small assessment cohort summary suppresses average and csv omits student identifiers',async()=>{
 const db=new DB();await boot(db);attempt(db);
 await call(db,teacher,'rubricSave',{expectedRevision:0,criteria,
   feedback:'تم تقييم المعايير بناء على سجلات موثقة'});
 await call(db,teacher,'rubricSubmit',{expectedRevision:1});
 await call(db,admin,'rubricApprove',{expectedRevision:2});
 const r=await call(db,admin,'rubricList',{format:'csv'});
 assert.equal(r.metrics.pageMeanApprovedScore,null);
 assert.equal(r.metrics.approved,1);
 assert.doesNotMatch(r.csv,/student_a/);
 assert.equal(r.items[0].score,91);
});

test('rejected competency can be revised and reapproved without retaining stale decision fields',async()=>{
 const db=new DB();
 await T.run({db,auth:teacher,input:{...common,action:'save',expectedRevision:0,profile:profile()},serverTimestamp:()=>100});
 await T.run({db,auth:teacher,input:{...common,action:'submit',expectedRevision:1},serverTimestamp:()=>100});
 await T.run({db,auth:admin,input:{...common,action:'reject',expectedRevision:2,
   reason:'يجب تحسين مخرجات التعلم'},serverTimestamp:()=>100});
 await T.run({db,auth:teacher,input:{...common,action:'save',expectedRevision:3,
   profile:profile({description:'وصف معدّل شامل'})},serverTimestamp:()=>100});
 assert.equal(db.get(`${root}/academy_competencies/skill_1`).decisionReason,undefined);
 await T.run({db,auth:teacher,input:{...common,action:'submit',expectedRevision:4},serverTimestamp:()=>100});
 await T.run({db,auth:admin,input:{...common,action:'approve',expectedRevision:5},serverTimestamp:()=>100});
 assert.equal(db.get(`${root}/academy_competencies/skill_1`).status,'published');
});
test('rejected rubric returns to editable draft and can be independently reapproved',async()=>{
 const db=new DB();await boot(db);attempt(db);
 await call(db,teacher,'rubricSave',{expectedRevision:0,criteria,
   feedback:'المخرجات التعليمية واضحة حسب دليل الاختبار'});
 await call(db,teacher,'rubricSubmit',{expectedRevision:1});
 await call(db,admin,'rubricReject',{expectedRevision:2,
   reason:'تحتاج الفقرات إلى دليل أوسع'});
 await call(db,teacher,'rubricSave',{expectedRevision:3,criteria,
   feedback:'أضفنا مراجعة معايير كافية ومستوفية للأدلة'});
 await call(db,teacher,'rubricSubmit',{expectedRevision:4});
 const done=await call(db,admin,'rubricApprove',{expectedRevision:5});
 assert.equal(done.status,'approved');
});

test('V6.49 rubric accepts only approved, criterion-bound private performance evidence',async()=>{
 const Evidence=require('../functions/academy_competency_evidence_logic.cjs');
 const db=new DB();await boot(db);attempt(db);
 const id='ev_0123456789ABCDEFGHIJKL';
 const file={recordId:id,institutionId:inst,courseId:'course_1',
   competencyId:'skill_1',cohortId:'cohort_1',criterionId:'reason',
   studentUid:student.uid,status:'submitted',revision:3,skillRevision:3,
   filename:'my-work.pdf',mimeType:'application/pdf',sizeBytes:300,
   sha256:'a'.repeat(64),description:'توضيح إجراءات حل المسألة التعليمية'};
 const filePath=`${root}/academy_competency_evidence/${id}`;
 const receiptPath=`${root}/academy_competency_evidence_audit/${id}_r3`;
 db.put(filePath,file);
 db.put(receiptPath,{recordId:id,revision:3,digest:Evidence.digest(file)});
 const linked=[{...criteria[0],evidenceId:id},criteria[1]];
 await assert.rejects(call(db,teacher,'rubricSave',{
   expectedRevision:0,criteria:linked,feedback:'دليل من المحفظة معتمد بشريًا'}),
   /rubric_performance_evidence_unapproved/);
 file.status='approved';file.revision=4;
 db.put(filePath,file);db.put(`${root}/academy_competency_evidence_audit/${id}_r4`,{
   recordId:id,revision:4,digest:Evidence.digest(file)});
 const saved=await call(db,teacher,'rubricSave',{
   expectedRevision:0,criteria:linked,feedback:'دليل من المحفظة معتمد بشريًا'});
 const row=db.get(`${root}/academy_competency_rubric_assessments/${saved.assessmentId}`);
 assert.deepEqual(row.performanceEvidence.reason,{evidenceId:id,revision:4});
 // Changing the evidence metadata after saving always blocks submission.
 db.get(filePath).description='tampered';
 await assert.rejects(call(db,teacher,'rubricSubmit',{
   expectedRevision:1}),/competency_evidence_audit_failed/);
});
