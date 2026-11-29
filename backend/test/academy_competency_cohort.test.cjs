'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_training_assignments_logic.cjs');
const G=require('../functions/academy_competencies_logic.cjs');
const S=require('../functions/academy_competency_cohort_logic.cjs');
const Dept=require('../functions/academy_department_enterprise_transaction.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const C=require('../functions/academy_course_progress_transaction.cjs');
const Proof=require('../functions/academy_lesson_completion_transaction.cjs');
const Quiz=require('../functions/academy_practice_quizzes_transaction.cjs');
const Unit=require('../functions/academy_unit_cohort_rate_transaction.cjs');
const Pre=require('../functions/academy_unit_prerequisites.cjs');
const inst='academy_inst',prefix=`institutions/${inst}`;
const admin={uid:'admin_1',token:{role:'admin',institutionId:inst,email_verified:true}};
const teacher={uid:'teacher_1',token:{role:'teacher',institutionId:inst,email_verified:true}};
const student={uid:'student_a',token:{role:'student',institutionId:inst,email_verified:true}};
const anc={course:{recordId:'course_1',revision:7,outline:[{id:'unit_1',title:'Unit'}],lastEditorUid:'teacher_1'},
  department:{recordId:'department_1'},track:{recordId:'track_1'},
  discipline:{recordId:'discipline_1'},program:{recordId:'program_1'}};
const guards={courseRevision:7,catalogEpoch:1,completionEpoch:1,enrollmentEpoch:6,
  admissionEpoch:1,activeCount:6,cohortRevision:3,termId:'term_1',termRevision:1};
C.courseAncestry=async()=>structuredClone(anc);
Unit.readGuards=async tx=>({...guards,
  activeCount:tx.db.counterCount??guards.activeCount,
  enrollmentEpoch:tx.db.enrollmentEpoch??guards.enrollmentEpoch});
Proof.employeeProof=async (tx,_root,_actor,_anc,_cohort,uid)=>{
  if(uid==='student_f')throw Error('program_admission_required');
  return {enrollmentRecordId:`enroll_${uid}`};
};
Pre.assertLessonUnlocked=async()=>{};
Quiz.quizRow=async (_tx,_ctx,id)=>({quizId:id,lessonId:'lesson_1',status:'published',revision:1});
Quiz.attemptRow=async (tx,_ctx,_quiz,uid)=>({row:tx.db.scores[uid]===undefined?null:{
  cohortId:tx.db.previousCohort?.[uid]||'cohort_1',enrollmentRecordId:`enroll_${uid}`,bestPercentage:tx.db.scores[uid]}});
const T=require('../functions/academy_competency_cohort_transaction.cjs');
class Query{
  constructor(path,filters=[],cursor=null,n=Infinity){Object.assign(this,{path,filters,cursor,n,isQuery:true});}
  where(field,op,value){return new Query(this.path,[...this.filters,{field,op,value}],this.cursor,this.n);}
  orderBy(field){if(field!=='__name__')throw Error('bad_order');return this;}
  startAfter(v){return new Query(this.path,this.filters,v,this.n);}
  limit(n){return new Query(this.path,this.filters,this.cursor,n);}
}
class DB{
  constructor(count=6){this.docs=new Map();this.scores={student_a:90,student_b:75,
    student_c:30,student_e:95};this.counterCount=count;this.enrollmentEpoch=6;this.seed(count);}
  doc(path){const db=this;return {path,id:path.split('/').at(-1),collection(n){return db.collection(`${path}/${n}`)}};}
  collection(path){return {doc:id=>this.doc(`${path}/${id}`),where:(f,o,v)=>new Query(path).where(f,o,v)};}
  put(path,row){this.docs.set(`${prefix}/${path}`,structuredClone(row));}
  get(path){return this.docs.get(`${prefix}/${path}`);}
  snapshot(path){const row=this.docs.get(path);return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};}
  query(q){const rows=[...this.docs.entries()].filter(([path,row])=>
    path.startsWith(`${q.path}/`)&&!path.slice(q.path.length+1).includes('/')&&
    q.filters.every(f=>f.op==='=='&&row[f.field]===f.value)&&
    (!q.cursor||path.split('/').at(-1)>q.cursor))
    .sort((a,b)=>a[0].localeCompare(b[0])).slice(0,q.n)
    .map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
    return {size:rows.length,docs:rows};}
  async runTransaction(fn){const writes=[];
    const tx={db:this,get:async r=>r.isQuery?this.query(r):this.snapshot(r.path),
      create:(r,row)=>writes.push(['create',r.path,row]),set:(r,row)=>writes.push(['set',r.path,row])};
    const result=await fn(tx);
    for(const [kind,path]of writes)if(kind==='create'&&this.docs.has(path))throw Error('duplicate');
    for(const [,path,row]of writes)this.docs.set(path,structuredClone(row));
    return result;}
  seed(count){
    this.put(`academy_department_access/${Dept.accessKey('department_1',admin.uid)}`,
      {departmentId:'department_1',userUid:admin.uid,active:true,rights:['view','edit','approve']});
    this.put(`academy_department_access/${Dept.accessKey('department_1',teacher.uid)}`,
      {departmentId:'department_1',userUid:teacher.uid,active:true,rights:['view','edit']});
    const profile=G.profile({kind:'competency',domain:'رياضيات',title:'حل المعادلات',
      description:'إتقان الحل',outcomes:['حل المعادلة'],
      rubric:[{id:'one',title:'التفسير',weight:100}],
      levels:[{title:'أساسي',threshold:50},{title:'متقن',threshold:100}],
      lessonIds:['lesson_1'],quizIds:['quiz_1'],prerequisiteIds:[],
      minimumEvidence:1,passingScore:70});
    const skill={...profile,competencyId:'skill_1',institutionId:inst,courseId:'course_1',
      status:'published',revision:3,ownerUid:teacher.uid,reviewerUid:admin.uid};
    this.put('academy_competencies/skill_1',skill);
    this.put('academy_competency_receipts/skill_1_r3',{
      competencyId:'skill_1',revision:3,digest:G.digest(skill)});
    const lesson={recordId:'lesson_1',type:'lesson',parentId:'course_1',
      institutionId:inst,revision:3,status:'published',unitId:'unit_1'};
    this.put('academy_catalog/lesson_1',lesson);
    this.put('academy_department_records/cohort_1',{
      institutionId:inst,recordId:'cohort_1',departmentId:'department_1',type:'cohort',
      current:{active:true,trackId:'track_1',specializationId:'discipline_1',title:'الأولى أ'}});
    for(const uid of ['student_a','student_b','student_c','student_d','student_e','student_f'].slice(0,count)){
      const membershipId=D.enrollmentKey('department_1','cohort_1',uid);
      this.put(`academy_department_memberships/${membershipId}`,
        {cohortId:'cohort_1',departmentId:'department_1',active:true,
          recordId:`enroll_${uid}`,studentUid:uid});
    }
  }
}
const common={institutionId:inst,courseId:'course_1',competencyId:'skill_1',cohortId:'cohort_1'};
const call=(db,action,expectedRevision,who=admin,extra={})=>T.run({db,auth:who,
  input:{...common,action,...extra,...(expectedRevision===undefined?{}:{expectedRevision})},
  now:()=>new Date('2026-11-22T12:00:00.000Z'),serverTimestamp:()=>1234});
async function finish(db){let r=await call(db,'cohortRateStart',0);
  for(let k=0;k<100&&!r.report.complete;k++)r=await call(db,'cohortRateAdvance',r.report.revision);
  return r;
}
test('pure scan state refuses inconsistent denominators and suppresses small cohorts',()=>{
  assert.notEqual(S.key('c','x','a','m'),S.key('c','x','a','n'));
  assert.notEqual(S.epochKey('c','x'),S.epochKey('c','y'));
  assert.equal(S.publicState({status:'scanning',eligible:100},true).masteryRatePercent,null);
  assert.equal(S.publicState({status:'completed',eligible:4,mastered:4,evidenceComplete:4},true).privacySuppressed,true);
  assert.equal(S.publicState({status:'completed',eligible:5,mastered:3,evidenceComplete:4,
    scoreSum:290},true).masteryRatePercent,60);
});
test('full verified active roster scanned one member per step, no partial ratios',async()=>{
  const db=new DB();let result=await call(db,'cohortRateStart',0);
  assert.equal(result.report.complete,false);assert.equal(result.report.masteryRatePercent,null);
  for(let k=0;k<5;k++){
    result=await call(db,'cohortRateAdvance',result.report.revision);
    assert.equal(result.report.complete,false);assert.equal(result.report.masteryRatePercent,null);
  }
  result=await call(db,'cohortRateAdvance',result.report.revision);
  assert.equal(result.report.complete,true);
  assert.deepEqual([result.report.processed,result.report.eligible,result.report.excludedUnadmitted,
    result.report.mastered,result.report.evidenceComplete,result.report.masteryRatePercent,
    result.report.evidenceCoveragePercent,result.report.averageVerifiedScore],
  [6,5,1,3,4,60,80,null]);
  assert.equal(JSON.stringify(result).includes('student_a'),false);
  assert.equal(JSON.stringify(result).includes('enroll_student'),false);
  const status=await call(db,'cohortRateStatus');assert.equal(status.current,true);
  assert.equal(status.report.masteryRatePercent,60);
});
test('mean appears only when at least five verified scores exist',async()=>{
  const db=new DB();db.scores.student_d=80;
  const r=await finish(db);
  assert.equal(r.report.evidenceComplete,5);
  assert.equal(r.report.averageVerifiedScore,74);
});
test('missing/revoked department grant blocks reports and directories',async()=>{
  const db=new DB();db.docs.delete(`${prefix}/academy_department_access/${Dept.accessKey('department_1',admin.uid)}`);
  await assert.rejects(call(db,'cohortRateStart',0),/department_permission_denied/);
  await assert.rejects(call(db,'cohortDirectory'),/department_permission_denied/);
});
test('teacher cannot read full cohort rate; student cannot query students',async()=>{
  await assert.rejects(call(new DB(),'cohortRateStart',0,teacher),/permission_denied/);
  await assert.rejects(call(new DB(),'cohortStudents',undefined,student),/permission_denied/);
});
test('current quiz evidence epoch invalidates a complete aggregate',async()=>{
  const db=new DB(),last=await finish(db);
  assert.equal(last.report.masteryRatePercent,60);
  await T.bumpEvidenceEpoch({get:async ref=>db.snapshot(ref.path),
    create:(ref,row)=>db.docs.set(ref.path,row),set:(ref,row)=>db.docs.set(ref.path,row)},
  db.doc(prefix),'course_1','cohort_1',()=>12);
  const status=await call(db,'cohortRateStatus');
  assert.equal(status.current,false);assert.equal(status.report.masteryRatePercent,null);
  await assert.rejects(call(db,'cohortRateAdvance',last.report.revision),/stale_restart_required/);
  const again=await call(db,'cohortRateStart',last.report.revision);
  assert.equal(again.report.status,'scanning');assert.equal(again.report.processed,0);
});
test('new evidence epoch only changes relevant course and cohort',async()=>{
  const db=new DB();const next=await db.runTransaction(tx=>
    T.bumpEvidenceEpoch(tx,db.doc(prefix),'course_1','cohort_1',()=>10));
  assert.equal(next,1);
  assert.equal(await db.runTransaction(tx=>T.epochRead(tx,db.doc(prefix),'course_1','cohort_1')),1);
  assert.equal(await db.runTransaction(tx=>T.epochRead(tx,db.doc(prefix),'course_1','cohort_2')),0);
});
test('changed enrollment epoch invalidates a partial scan',async()=>{
  const db=new DB();const initial=await call(db,'cohortRateStart',0);
  db.enrollmentEpoch++;
  await assert.rejects(call(db,'cohortRateAdvance',initial.report.revision),/stale_restart_required/);
});
test('roster counter mismatch never produces a made-up total',async()=>{
  const db=new DB(5);db.counterCount=6;
  const r=await call(db,'cohortRateStart',0);
  let revision=r.report.revision;
  for(let i=0;i<4;i++){const page=await call(db,'cohortRateAdvance',revision);revision=page.report.revision;}
  await assert.rejects(call(db,'cohortRateAdvance',revision),/roster_counter_mismatch/);
});
test('membership document ID forgery is rejected',async()=>{
  const db=new DB(1);db.counterCount=2;
  db.put(`academy_department_memberships/${'0'.repeat(64)}`,{
    cohortId:'cohort_1',departmentId:'department_1',active:true,
    recordId:'enroll_student_a',studentUid:'student_a'});
  await call(db,'cohortRateStart',0);
  await assert.rejects(call(db,'cohortRateAdvance',1),/membership_integrity_failed/);
});
test('tampered audit digest blocks old totals',async()=>{
  const db=new DB();await finish(db);
  const sid=S.key('course_1','skill_1','cohort_1',admin.uid);
  const record=db.get(`academy_competency_cohort_scans/${sid}`);
  db.get(`academy_competency_cohort_scan_audit/${sid}_r${record.revision}`).digest='tampered';
  await assert.rejects(call(db,'cohortRateStatus'),/scan_audit_failed/);
});
test('a changed competency or its lesson invalidates a scan',async()=>{
  const db=new DB();let r=await call(db,'cohortRateStart',0);
  db.get('academy_catalog/lesson_1').revision++;
  await assert.rejects(call(db,'cohortRateAdvance',r.report.revision),/stale_restart_required/);
  // Changed row without a correct receipt fails instead of ignoring tampering.
  db.get('academy_competencies/skill_1').revision++;
  await assert.rejects(call(db,'cohortRateStatus'),/competency_receipt_failed/);
});
test('staff directory and verified pupil picker use pagination and do not disclose to student',async()=>{
  const db=new DB();const directory=await call(db,'cohortDirectory');
  assert.equal(directory.items[0].id,'cohort_1');
  const students=await call(db,'cohortStudents',undefined,admin);
  assert.equal(students.items.length,5);
  assert.equal(students.hasMore,true);
  const next=await call(db,'cohortStudents',undefined,admin,{cursor:students.nextCursor});
  assert.equal(next.items.length,0); // student_f is not admitted
  assert.equal(next.hasMore,false);
});
test('small completed cohort suppresses percentages despite complete source scan',async()=>{
  const r=await finish(new DB(4));
  assert.equal(r.report.complete,true);
  assert.equal(r.report.eligible,4);
  assert.equal(r.report.privacySuppressed,true);
  assert.equal(r.report.masteryRatePercent,null);
  assert.equal(r.report.mastered,null);
});
test('empty roster finishes without inventing zero mastery',async()=>{
  const result=await finish(new DB(0));
  assert.equal(result.report.complete,true);
  assert.equal(result.report.eligible,0);
  assert.equal(result.report.masteryRatePercent,null);
});
test('authorized teacher can pick verified students but cannot see full cohort totals',async()=>{
  const db=new DB();
  const list=await call(db,'cohortStudents',undefined,teacher);
  assert.equal(list.items.length,5);
  assert.ok(list.items.every(x=>x.studentUid.startsWith('student_')));
  await assert.rejects(call(db,'cohortRateStatus',undefined,teacher),/permission_denied/);
  db.docs.delete(`${prefix}/academy_department_access/${Dept.accessKey('department_1',teacher.uid)}`);
  await assert.rejects(call(db,'cohortStudents',undefined,teacher),/department_permission_denied/);
});
test('no data or partial report is exposed on initial status',async()=>{
  const result=await call(new DB(),'cohortRateStatus');
  assert.equal(result.current,false);
  assert.equal(result.report,null);
});

test('an old verified attempt from a different cohort is excluded rather than counted',async()=>{
  const db=new DB();db.previousCohort={student_a:'previous_cohort'};
  const r=await finish(db);
  assert.equal(r.report.complete,true);
  assert.equal(r.report.evidenceComplete,3);
  assert.equal(r.report.mastered,2);
  assert.equal(r.report.masteryRatePercent,40);
});
test('opt-in background execution is revision-locked and explicit, stoppable by admin',async()=>{
  const db=new DB();
  let state=await call(db,'cohortRateStart',0);
  assert.equal(state.report.backgroundEnabled,false);
  await assert.rejects(call(db,'cohortRateAuto',state.report.revision,teacher,{enabled:true}),
    /permission_denied|department_permission_denied/);
  await assert.rejects(call(db,'cohortRateAuto',state.report.revision,admin,{enabled:'yes'}),
    /invalid_competency_auto_setting/);
  state=await call(db,'cohortRateAuto',state.report.revision,admin,{enabled:true});
  assert.equal(state.report.backgroundEnabled,true);
  await assert.rejects(call(db,'cohortRateAuto',state.report.revision-1,admin,{enabled:false}),
    /revision_conflict/);
  let resumed=await call(db,'cohortRateAdvance',state.report.revision);
  assert.equal(resumed.report.backgroundEnabled,true);
  resumed=await call(db,'cohortRateAuto',resumed.report.revision,admin,{enabled:false});
  assert.equal(resumed.report.backgroundEnabled,false);
  assert.equal(resumed.report.processed,1);
});
test('automatic mode is cleared on completion and cannot be enabled for completed reports',async()=>{
  const db=new DB(),initial=await call(db,'cohortRateStart',0);
  let r=await call(db,'cohortRateAuto',initial.report.revision,admin,{enabled:true});
  while(!r.report.complete)r=await call(db,'cohortRateAdvance',r.report.revision);
  assert.equal(r.report.backgroundEnabled,false);
  await assert.rejects(call(db,'cohortRateAuto',r.report.revision,admin,{enabled:true}),
    /competency_cohort_scan_not_active/);
});

test('V6.49 immutable historical cohort snapshot is produced only after a complete scan',async()=>{
  const H=require('../functions/academy_competency_history.cjs');
  const db=new DB(),first=await call(db,'cohortRateStart',0);
  assert.equal(db.query(new Query(`${prefix}/academy_competency_history`)).size,0);
  let r=first;
  for(let i=0;i<7&&!r.report.complete;i++)r=await call(db,'cohortRateAdvance',r.report.revision);
  assert.equal(r.report.complete,true);
  const snapshots=db.query(new Query(`${prefix}/academy_competency_history`));
  assert.equal(snapshots.size,1);
  assert.equal(snapshots.docs[0].data().eligible,5);
  const listed=await H.run({db,auth:admin,input:{action:'cohortHistoryList',
    institutionId:inst,courseId:'course_1',competencyId:'skill_1'}});
  assert.equal(listed.items.length,1);
  assert.equal(listed.items[0].historical,true);
  assert.equal(listed.items[0].current,false);
  assert.equal(listed.items[0].masteryRatePercent,60);
  assert.equal(JSON.stringify(listed).includes('student_a'),false);
  assert.match((await H.run({db,auth:admin,input:{action:'cohortHistoryList',
    institutionId:inst,courseId:'course_1',competencyId:'skill_1',format:'csv'}})).csv,
    /تاريخي تدريبي/);
});
test('V6.49 historic comparison rejects same report and forged receipts',async()=>{
  const H=require('../functions/academy_competency_history.cjs');
  const db=new DB();await finish(db);
  const report=db.query(new Query(`${prefix}/academy_competency_history`)).docs[0];
  const id=report.id;
  await assert.rejects(H.run({db,auth:admin,input:{action:'cohortHistoryCompare',
    institutionId:inst,courseId:'course_1',competencyId:'skill_1',leftId:id,rightId:id}}),
    /distinct_snapshots_required/);
  const key=`${prefix}/academy_competency_history_audit/${id}`;
  db.docs.get(key).digest='invalid';
  await assert.rejects(H.run({db,auth:admin,input:{action:'cohortHistoryList',
    institutionId:inst,courseId:'course_1',competencyId:'skill_1'}}),
    /history_audit_failed/);
});

test('V6.49 two separately completed scan snapshots can be compared historically without student disclosure',async()=>{
  const H=require('../functions/academy_competency_history.cjs');
  const db=new DB();const first=await finish(db);
  db.scores.student_c=90;
  await db.runTransaction(tx=>T.bumpEvidenceEpoch(tx,db.doc(prefix),
    'course_1','cohort_1',()=>123));
  let r=await call(db,'cohortRateStart',first.report.revision);
  for(let i=0;i<8&&!r.report.complete;i++)r=await call(db,'cohortRateAdvance',r.report.revision);
  assert.equal(r.report.complete,true);
  const history=db.query(new Query(`${prefix}/academy_competency_history`)).docs
    .map(d=>d.data()).sort((a,b)=>a.sourceRevision-b.sourceRevision);
  assert.equal(history.length,2);
  const compared=await H.run({db,auth:admin,input:{action:'cohortHistoryCompare',
    institutionId:inst,courseId:'course_1',competencyId:'skill_1',
    leftId:history[0].historyId,rightId:history[1].historyId}});
  assert.equal(compared.left.masteryRatePercent,60);
  assert.equal(compared.right.masteryRatePercent,80);
  assert.equal(compared.deltaMasteryPercent,20);
  assert.equal(compared.left.current,false);
  assert.equal(compared.right.current,false);
  assert.equal(JSON.stringify(compared).includes('student_c'),false);
  await assert.rejects(H.run({db,auth:teacher,input:{action:'cohortHistoryList',
    institutionId:inst,courseId:'course_1',competencyId:'skill_1'}}),/permission_denied/);
});
