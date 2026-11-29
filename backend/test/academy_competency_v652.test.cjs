'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const G=require('../functions/academy_competencies_logic.cjs');
const L=require('../functions/academy_training_assignments_logic.cjs');
const S=require('../functions/academy_competency_cohort_gaps_logic.cjs');
const T=require('../functions/academy_competency_cohort_gaps_transaction.cjs');
const C=require('../functions/academy_course_progress_transaction.cjs');
const Unit=require('../functions/academy_unit_cohort_rate_transaction.cjs');
const Proof=require('../functions/academy_lesson_completion_transaction.cjs');
const R=require('../functions/academy_competency_rubric_logic.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const Dept=require('../functions/academy_department_enterprise_transaction.cjs');
const E=require('../functions/academy_examination_logic.cjs');
const Exam=require('../functions/academy_exam_eligibility.cjs');
const Criterion=require('../functions/academy_competency_criterion_links.cjs');
const inst='academy_inst',prefix=`institutions/${inst}`;
const actor={uid:'admin_1',token:{role:'admin',institutionId:inst,email_verified:true}};
const teacher={uid:'teacher_1',token:{role:'teacher',institutionId:inst,email_verified:true}};
const ancient={course:{recordId:'course_1',revision:7,outline:[],lastEditorUid:'teacher_1'},
  department:{recordId:'department_1'},track:{recordId:'track_1'},
  discipline:{recordId:'discipline_1'},program:{recordId:'program_1'}};
const guards={courseRevision:7,catalogEpoch:1,completionEpoch:1,enrollmentEpoch:6,
  admissionEpoch:1,activeCount:6,cohortRevision:3,termId:'term_1',termRevision:2};
C.courseAncestry=async()=>structuredClone(ancient);
Unit.readGuards=async tx=>({...guards,activeCount:tx.db.activeCount,
  enrollmentEpoch:tx.db.enrollmentEpoch});
Proof.employeeProof=async(_tx,_root,_auth,_anc,_cohort,uid)=>{
  if(uid==='student_f')throw Error('program_admission_required');
  return {enrollmentRecordId:`enroll_${uid}`};
};
class Query{
  constructor(path,filters=[],cursor=null,limit=Infinity){
    Object.assign(this,{path,filters,cursor,count:limit,isQuery:true});
  }
  where(field,op,value){return new Query(this.path,[...this.filters,{field,op,value}],this.cursor,this.count);}
  orderBy(field){assert.equal(field,'__name__');return this;}
  startAfter(cursor){return new Query(this.path,this.filters,cursor,this.count);}
  limit(n){return new Query(this.path,this.filters,this.cursor,n);}
}
class MockDB{
  constructor(n=6){this.docs=new Map();this.activeCount=n;this.enrollmentEpoch=6;this.seed(n);}
  doc(p){const db=this;return {path:p,id:p.split('/').at(-1),collection:x=>db.collection(p+'/'+x)};}
  collection(p){return {doc:id=>this.doc(p+'/'+id),where:(f,o,v)=>new Query(p).where(f,o,v)};}
  put(p,row){this.docs.set(prefix+'/'+p,structuredClone(row));}
  get(p){return this.docs.get(prefix+'/'+p);}
  snap(p){const v=this.docs.get(p);return v?{exists:true,data:()=>structuredClone(v)}:{exists:false};}
  query(q){const docs=[...this.docs.entries()].filter(([p,row])=>
    p.startsWith(q.path+'/')&&!p.slice(q.path.length+1).includes('/')&&
    q.filters.every(f=>f.op==='=='&&row[f.field]===f.value)&&
    (!q.cursor||p.split('/').at(-1)>q.cursor)).sort((a,b)=>a[0].localeCompare(b[0]))
    .slice(0,q.count).map(([p,row])=>({id:p.split('/').at(-1),exists:true,
      data:()=>structuredClone(row)}));
    return {size:docs.length,docs};}
  async runTransaction(fn){const writes=[];const tx={db:this,
    get:async ref=>ref.isQuery?this.query(ref):this.snap(ref.path),
    create:(ref,row)=>writes.push(['create',ref.path,row]),
    set:(ref,row)=>writes.push(['set',ref.path,row])};
    const result=await fn(tx);
    for(const [action,p]of writes)if(action==='create'&&this.docs.has(p))throw Error('duplicate_write');
    for(const [,p,row]of writes)this.docs.set(p,structuredClone(row));
    return result;}
  seed(n){
    this.put(`academy_department_access/${Dept.accessKey('department_1',actor.uid)}`,
      {departmentId:'department_1',userUid:actor.uid,active:true,rights:['view','edit','approve']});
    const profile=G.profile({kind:'competency',domain:'رياضيات',title:'التحليل الرياضي',
      outcomes:['إتقان التحليل'],rubric:[{id:'cr1',title:'تفسير',weight:60},
        {id:'cr2',title:'تطبيق',weight:40}],levels:[{title:'نهائي',threshold:100}],
      lessonIds:['lesson_1'],quizIds:['quiz_1'],prerequisiteIds:[],
      minimumEvidence:1,passingScore:70});
    this.skill={...profile,competencyId:'skill_1',institutionId:inst,courseId:'course_1',
      status:'published',revision:3,ownerUid:teacher.uid,reviewerUid:actor.uid};
    this.put('academy_competencies/skill_1',this.skill);
    this.put('academy_competency_receipts/skill_1_r3',{competencyId:'skill_1',revision:3,digest:G.digest(this.skill)});
    const names=['student_a','student_b','student_c','student_d','student_e','student_f'];
    names.slice(0,n).forEach((uid,i)=>{
      const id=D.enrollmentKey('department_1','cohort_1',uid);
      this.put(`academy_department_memberships/${id}`,{recordId:`enroll_${uid}`,
        studentUid:uid,departmentId:'department_1',cohortId:'cohort_1',active:true});
      if(i===5)return;
      const grade=i===0?20:80;
      this.addRubric(uid,1,grade,grade);
      if(i===0){this.addRubric(uid,2,90,80);}
    });
  }
  addRubric(uid,cycle,first,second,{status='approved',enrollmentId=`enroll_${uid}`}={}){
    const id=R.key('skill_1','cohort_1',uid,cycle);
    const row={assessmentId:id,institutionId:inst,courseId:'course_1',
      cohortId:'cohort_1',competencyId:'skill_1',competencyRevision:3,cycle,studentUid:uid,
      teacherUid:teacher.uid,reviewerUid:actor.uid,status,revision:3,
      enrollmentRecordId:enrollmentId,score:Math.round((60*first+40*second)/100),
      criteria:[{criterionId:'cr1',score:first,weight:60},
        {criterionId:'cr2',score:second,weight:40}]};
    this.put(`academy_competency_rubric_assessments/${id}`,row);
    this.put(`academy_competency_rubric_audit/${id}_r3`,
      {assessmentId:id,revision:3,digest:R.digest(row)});
  }
}
const shared={institutionId:inst,courseId:'course_1',competencyId:'skill_1',cohortId:'cohort_1'};
const call=(db,action,rev,options={},auth=actor)=>T.run({db,auth,
  input:{...shared,action,...options,...(rev===undefined?{}:{expectedRevision:rev})},
  now:()=>new Date('2026-11-22T15:00:00.000Z'),serverTimestamp:()=>12345});
async function scan(db){let r=await call(db,'cohortGapStart',0);
  for(let i=0;i<25&&!r.report.complete;i++)r=await call(db,'cohortGapAdvance',r.report.revision);
  return r;
}
test('whole-roster gap: five admitted learners and one unadmitted, deduplicated latest rubric cycle',async()=>{
  const db=new MockDB();let r=await call(db,'cohortGapStart',0);
  assert.equal(r.report.criteria[0].gapRatePercent,null);
  for(let i=0;i<5;i++){
    r=await call(db,'cohortGapAdvance',r.report.revision);
    assert.equal(r.report.complete,false);assert.equal(r.report.criteria[0].meanScore,null);
  }
  r=await call(db,'cohortGapAdvance',r.report.revision);
  assert.equal(r.report.complete,true);
  assert.deepEqual([r.report.processed,r.report.eligible,r.report.excludedUnadmitted,
    r.report.assessed,r.report.coverageRatePercent], [6,5,1,5,100]);
  assert.equal(r.report.criteria[0].belowThreshold,0);
  assert.equal(r.report.criteria[0].meanScore,82);
  assert.equal(JSON.stringify(r).includes('student_a'),false);
  const csv=await call(db,'cohortGapExport');
  assert.match(csv.csv,/تفسير/);assert.equal(csv.csv.includes('student_a'),false);
});
test('incomplete, stale and small-group scans refuse CSV and privacy data',async()=>{
  const db=new MockDB(4);
  await assert.rejects(call(db,'cohortGapExport'),/report_not_publishable/);
  const r=await scan(db);
  assert.equal(r.report.complete,true);assert.equal(r.report.privacySuppressed,true);
  assert.equal(r.report.criteria[0].assessed,null);
  await assert.rejects(call(db,'cohortGapExport'),/report_not_publishable/);
});
test('all old cycles refer to obsolete enrollments: no current assessment counted',async()=>{
  const db=new MockDB();for(const uid of ['student_a','student_b','student_c','student_d','student_e']){
    for(const cycle of uid==='student_a'?[1,2]:[1]){
      const id=R.key('skill_1','cohort_1',uid,cycle);
      const row=db.get(`academy_competency_rubric_assessments/${id}`);
      row.enrollmentRecordId='old_enrollment';
      db.get(`academy_competency_rubric_audit/${id}_r3`).digest=R.digest(row);
    }
  }
  const r=await scan(db);
  assert.equal(r.report.eligible,5);
  assert.equal(r.report.assessed,null);
  assert.equal(r.report.privacySuppressed,true);
});
test('new approval invalidates completed report through the same original rubric epoch',async()=>{
  const db=new MockDB(),r=await scan(db);
  assert.equal(r.report.complete,true);
  await db.runTransaction(tx=>T.bumpRubricEpoch(tx,db.doc(prefix),'course_1',
    'skill_1','cohort_1',()=>12345));
  const status=await call(db,'cohortGapStatus');
  assert.equal(status.current,false);
  assert.equal(status.report.criteria[0].meanScore,null);
  await assert.rejects(call(db,'cohortGapExport'),/report_not_publishable/);
  await assert.rejects(call(db,'cohortGapAdvance',r.report.revision),/stale_restart_required/);
});
test('changed approved rubric without receipt fails closed',async()=>{
  const db=new MockDB();const start=await call(db,'cohortGapStart',0);
  for(const [path,row]of db.docs.entries())if(path.includes('academy_competency_rubric_assessments/')&&
    row.studentUid==='student_a'&&row.cycle===2)row.criteria[0].score=10;
  // The target candidate may not be first in the hash-order roster; no forged report can complete.
  let r=start;await assert.rejects((async()=>{
    for(let i=0;i<6;i++)r=await call(db,'cohortGapAdvance',r.report.revision);
  })(),/rubric_assessment_receipt_failed/);
});
test('revoked grant and non-admin cannot fetch cohort stats',async()=>{
  const db=new MockDB();
  await assert.rejects(call(db,'cohortGapStatus',undefined,{},teacher),/permission_denied/);
  db.docs.delete(`${prefix}/academy_department_access/${Dept.accessKey('department_1',actor.uid)}`);
  await assert.rejects(call(db,'cohortGapStart',0),/department_permission_denied/);
});
test('roster epoch and total mismatch invalidate instead of releasing partial percentages',async()=>{
  const db=new MockDB(5);db.activeCount=6;
  let r=await call(db,'cohortGapStart',0);
  for(let i=0;i<4;i++)r=await call(db,'cohortGapAdvance',r.report.revision);
  await assert.rejects(call(db,'cohortGapAdvance',r.report.revision),/roster_counter_mismatch/);
  db.enrollmentEpoch++;
  const status=await call(db,'cohortGapStatus');assert.equal(status.current,false);
});
test('tampering completed aggregate receipt blocks status and CSV',async()=>{
  const db=new MockDB();const r=await scan(db),id=S.key(inst,'course_1','skill_1','cohort_1',actor.uid);
  db.get(`academy_competency_cohort_gap_audit/${id}_r${r.report.revision}`).digest='tampered';
  await assert.rejects(call(db,'cohortGapStatus'),/scan_audit_failed/);
});
test('criterion mapping versions bind to approved exam questions and reject stale ids or content',()=>{
  const profile={rubric:[{id:'cr1',title:'T',weight:60},{id:'cr2',title:'A',weight:40}]};
  const refs=[{criterionId:'cr1',assignmentIds:[],questionIds:['q1'],
    examQuestionRefs:[{examId:'exam_1',examRevision:3,questionId:'q1'}]},
    {criterionId:'cr2',assignmentIds:[],questionIds:['q2']}];
  assert.deepEqual(Criterion.payload(profile,refs),[refs[0],refs[1]]);
  assert.throws(()=>Criterion.payload(profile,[{...refs[0],questionIds:[]},refs[1]]),
    /exam_question_must_match_criterion_bank/);
  assert.throws(()=>Criterion.payload(profile,[{...refs[0],examQuestionRefs:[
    {examId:'exam_1',examRevision:-1,questionId:'q1'}]},refs[1]]),/invalid_exam_question_references/);
  assert.throws(()=>Criterion.payload(profile,[{...refs[0],examQuestionRefs:[
    {examId:'exam_1',examRevision:3,questionId:'q1'},
    {questionId:'q1',examRevision:3,examId:'exam_1'}]},refs[1]]),/invalid_exam_question_references/);
});
test('criterion exam reference proof reads approved exam and bank with exact matching snapshot',async()=>{
  const db=new MockDB(0),bankQ={id:'q1',kind:'true_false',stem:'1+1=2 ?',points:1,
    outcomeIds:['unit'],options:[],rubric:null};
  db.put('academy_exam_question_bank/qb_department_1~q1',{
    institutionId:inst,departmentId:'department_1',question:bankQ,status:'active',revision:2});
  const bank=db.get('academy_exam_question_bank/qb_department_1~q1');
  db.put('academy_exam_question_bank_audit/qb_department_1~q1_r2',{digest:D.digestState(bank)});
  const orig=Exam.readExam;
  Exam.readExam=async()=>({examId:'exam_1',revision:3,status:'approved',
    courseId:'track_1',departmentId:'department_1',questions:[bankQ]});
  try{
    const links=[{criterionId:'cr1',assignmentIds:[],questionIds:['q1'],
      examQuestionRefs:[{examId:'exam_1',examRevision:3,questionId:'q1'}]}];
    const root=db.doc(prefix),tx={get:async ref=>db.snap(ref.path)};
    assert.deepEqual(await Criterion.references(tx,root,ancient,{lessonIds:['lesson_1']},links),
      {verifiedAssignments:0,verifiedQuestions:1,verifiedExams:1});
    Exam.readExam=async()=>({examId:'exam_1',revision:4,status:'approved',
      courseId:'track_1',departmentId:'department_1',questions:[bankQ]});
    await assert.rejects(Criterion.references(tx,root,ancient,{lessonIds:['lesson_1']},links),
      /exam_revision_changed/);
    Exam.readExam=async()=>({examId:'exam_1',revision:3,status:'approved',
      courseId:'track_1',departmentId:'department_1',questions:[{...bankQ,stem:'tampered'}]});
    await assert.rejects(Criterion.references(tx,root,ancient,{lessonIds:['lesson_1']},links),
      /question_snapshot_mismatch/);
  }finally{Exam.readExam=orig;}
});
test('V6.52 source wiring, private collections and score separation',()=>{
  const source=p=>fs.readFileSync(path.join(__dirname,'../..',p),'utf8');
  const api=source('backend/functions/academy_competencies.cjs');
  assert.match(api,/cohortGap/);assert.match(api,/criterion/);
  const rules=source('firestore.rules');
  for(const collection of ['academy_competency_cohort_gap_scans',
    'academy_competency_cohort_gap_audit','academy_competency_rubric_epochs'])
    assert.match(rules,new RegExp(`match /institutions/\\{institutionId\\}/${collection}`));
  assert.match(source('backend/functions/academy_competency_rubric_transaction.cjs'),
    /bumpRubricEpoch/);
  assert.match(source('lib/features/academy/academy_criterion_insights_screen.dart'),
    /cohortGapExport/);
});
test('10,000 synthetic rubric assessments aggregate without float precision drift',()=>{
  let state={assessed:0,criteria:S.empty([{id:'cr1',title:'تفسير',weight:60},
    {id:'cr2',title:'تطبيق',weight:40}])};
  for(let i=0;i<10000;i++)state=S.apply(state,{status:'approved',criteria:[
    {criterionId:'cr1',score:i%101,weight:60},
    {criterionId:'cr2',score:100-i%101,weight:40}]},70);
  assert.equal(state.assessed,10000);assert.equal(state.criteria[0].assessed,10000);
  assert.equal(state.criteria[1].scoreSum,1000000-state.criteria[0].scoreSum);
});

test('administrator can enable and disable audited scan background without changing progress',async()=>{
  const db=new MockDB(),start=await call(db,'cohortGapStart',0);
  const enabled=await call(db,'cohortGapAuto',start.report.revision,{enabled:true});
  assert.equal(enabled.report.backgroundEnabled,true);
  const disabled=await call(db,'cohortGapAuto',enabled.report.revision,{enabled:false});
  assert.equal(disabled.report.backgroundEnabled,false);
  assert.equal(disabled.report.processed,0);
  await assert.rejects(call(db,'cohortGapAuto',enabled.report.revision,{enabled:true}),/revision_conflict/);
});
test('100 enrolled pupil records never become percentage denominator of only assessed rows',async()=>{
  const db=new MockDB();
  for(let i=0;i<94;i++){
    const uid=`extra_${String(i).padStart(4,'0')}`;
    const id=D.enrollmentKey('department_1','cohort_1',uid);
    db.put(`academy_department_memberships/${id}`,{
      recordId:`enroll_${uid}`,studentUid:uid,departmentId:'department_1',
      cohortId:'cohort_1',active:true});
  }
  db.activeCount=100;
  let r=await call(db,'cohortGapStart',0);
  for(let i=0;i<101&&!r.report.complete;i++)r=await call(db,'cohortGapAdvance',r.report.revision);
  assert.equal(r.report.complete,true);
  assert.equal(r.report.processed,100);
  assert.equal(r.report.eligible,99);
  assert.equal(r.report.assessed,5);
  assert.equal(r.report.coverageRatePercent,5.05);
  assert.equal(r.report.missingRubric,94);
  assert.equal(r.report.criteria[0].assessed,5);
});
