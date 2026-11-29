'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const Dept=require('../functions/academy_department_enterprise_transaction.cjs');
const L=require('../functions/academy_training_assignments_logic.cjs');
const C=require('../functions/academy_course_progress_transaction.cjs');
const Comp=require('../functions/academy_lesson_completion_transaction.cjs');
const Pre=require('../functions/academy_unit_prerequisites.cjs');
const M=require('../functions/academy_unit_cohort_rate_logic.cjs');
const inst='academy_inst',base=`institutions/${inst}`;
const admin={uid:'admin_1',token:{institutionId:inst,email_verified:true,role:'admin'}};
const teacher={uid:'teacher_1',token:{institutionId:inst,email_verified:true,role:'teacher'}};
const anc={course:{recordId:'course_1',revision:5,outline:[{id:'unit_1',title:'Module'}]},
  program:{recordId:'program_1'},department:{recordId:'department_1'},
  discipline:{recordId:'discipline_1'},track:{recordId:'track_1'}};
C.courseAncestry=async()=>structuredClone(anc);
C.staffAccess=async()=>{}; // Unit test isolates reporting and pagination; real grants elsewhere.
Comp.employeeProof=async (_tx,_root,_auth,_anc,_cohortId,uid)=>{
  if(uid==='student_c')throw Error('program_admission_required');
  return {enrollmentRecordId:`enroll_${uid}`};
};
Pre.hasCompletedUnit=async (_tx,_root,_course,_unit,uid)=>uid==='student_a';
const R=require('../functions/academy_unit_cohort_rate_transaction.cjs');
class Query{
  constructor(db,path,filters=[],cursor=null,n=Infinity){Object.assign(this,{db,path,filters,cursor,n,isQuery:true});}
  where(f,o,v){return new Query(this.db,this.path,[...this.filters,{f,o,v}],this.cursor,this.n);}
  orderBy(){return this;}
  startAfter(cursor){return new Query(this.db,this.path,this.filters,cursor,this.n);}
  limit(n){return new Query(this.db,this.path,this.filters,this.cursor,n);}
}
class DB{
  constructor(count=3){this.docs=new Map();this.seed(count);}
  ref(path){const db=this;return {path,id:path.split('/').at(-1),
    collection(name){return db.collection(`${path}/${name}`)} };}
  collection(path){return {doc:id=>this.ref(`${path}/${id}`),
    where:(f,o,v)=>new Query(this,path).where(f,o,v)};}
  put(path,row){this.docs.set(`${base}/${path}`,structuredClone(row));}
  get(path){return this.docs.get(`${base}/${path}`);}
  snap(path){const row=this.docs.get(path);return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};}
  query(q){const docs=[...this.docs.entries()].filter(([path,row])=>
    path.startsWith(q.path+'/')&&!path.slice(q.path.length+1).includes('/')&&
    q.filters.every(({f,o,v})=>o==='=='&&row[f]===v)&&
    (!q.cursor||path.split('/').at(-1)>q.cursor))
    .sort((a,b)=>a[0].localeCompare(b[0]))
    .slice(0,q.n).map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
    return {docs,size:docs.length};}
  async runTransaction(fn){const db=this;return fn({
    get:async ref=>ref.isQuery?db.query(ref):db.snap(ref.path),
    set: (ref,val)=>db.docs.set(ref.path,structuredClone(val)),
    create:(ref,val)=>{if(db.docs.has(ref.path))throw Error('already_exists');
      db.docs.set(ref.path,structuredClone(val));},
  });}
  seed(count){
    this.put(`academy_department_access/${Dept.accessKey('department_1','admin_1')}`,{
      departmentId:'department_1',userUid:'admin_1',active:true,rights:['view','approve']});
    this.put('academy_department_cohort_counters/cohort_1',
      {activeEnrolled:count,enrollmentReportEpoch:7});
    this.put('academy_program_admissions/program_1',{admissionReportEpoch:11});
    this.put('academy_department_records/cohort_1',{recordId:'cohort_1',
      institutionId:inst,type:'cohort',departmentId:'department_1',revision:2,
      current:{active:true,trackId:'track_1',specializationId:'discipline_1',termId:'term_1'}});
    this.put('academy_department_records/term_1',{recordId:'term_1',
      institutionId:inst,type:'term',departmentId:'department_1',revision:1,current:{active:true}});
    for(const uid of ['student_a','student_b','student_c'].slice(0,count)){
      this.put(`academy_department_memberships/${D.enrollmentKey('department_1','cohort_1',uid)}`,
        {active:true,departmentId:'department_1',cohortId:'cohort_1',studentUid:uid,
          recordId:`enroll_${uid}`});
    }
  }
}
const input={institutionId:inst,courseId:'course_1',cohortId:'cohort_1',unitId:'unit_1'};
const call=(db,action,expectedRevision,auth=admin)=>R.runUnitCohortRate({db,auth,
  input:{...input,action:'unitCohortRate',operation:action,...(expectedRevision===undefined?{}:{expectedRevision})},
  now:()=>new Date('2026-11-21T10:00:00Z'),serverTimestamp:()=>null});
test('pure rate validates zero denominator and percentage without floats from inputs',()=>{
  assert.equal(M.rate(1,2),50);assert.equal(M.rate(1,3),33.33);
  assert.equal(M.rate(0,0),null);assert.throws(()=>M.rate(3,2),/unit_rate_integrity_failed/);
  assert.throws(()=>M.rate(-1,4),/unit_rate_integrity_failed/);
  assert.equal(M.id('c','u','co','admin'),M.id('c','u','co','admin'));
  assert.notEqual(M.cohortEpochId('c','co'),M.cohortEpochId('c','other'));
});
test('read all approved unique live memberships before showing the final rate',async()=>{
  const db=new DB();let r=await call(db,'start',0);
  assert.equal(r.report.complete,false);assert.equal(r.report.completionRatePercent,null);
  r=await call(db,'advance',1);
  assert.equal(r.report.status,'scanning');assert.equal(r.report.candidates,2);
  assert.equal(r.report.completionRatePercent,null);
  r=await call(db,'advance',2);
  assert.equal(r.report.complete,true);
  assert.deepEqual([r.report.candidates,r.report.verifiedEnrolled,r.report.excludedUnadmitted,
    r.report.completedCount,r.report.incompleteCount,r.report.completionRatePercent],
    [3,2,1,1,1,50]);
  assert.equal(JSON.stringify(r).includes('student_a'),false);
  assert.equal(JSON.stringify(r).includes('enroll_student'),false);
  const status=await call(db,'status');
  assert.equal(status.report.completionRatePercent,50);
  await assert.rejects(call(db,'advance',3),/unit_rate_already_completed/);
});
test('teacher and student are forbidden from institutional cohort report',async()=>{
  await assert.rejects(call(new DB(),'status',undefined,teacher),/permission_denied/);
  await assert.rejects(call(new DB(),'start',0,{uid:'student_a',token:{institutionId:inst,
    email_verified:true,role:'student'}}),/permission_denied/);
});
test('reused or stale revision is rejected without altering counts',async()=>{
  const db=new DB();await call(db,'start',0);
  await assert.rejects(call(db,'start',0),/revision_conflict/);
  await assert.rejects(call(db,'start',1),/unit_rate_scan_already_current/);
  await assert.rejects(call(db,'advance',0),/revision_conflict/);
  const status=await call(db,'status');assert.equal(status.report.revision,1);
});
test('changed enrollment epoch invalidates scan before final percentage',async()=>{
  const db=new DB();await call(db,'start',0);await call(db,'advance',1);
  db.get('academy_department_cohort_counters/cohort_1').enrollmentReportEpoch++;
  await assert.rejects(call(db,'advance',2),/unit_rate_stale_restart_required/);
  const r=await call(db,'status');assert.equal(r.current,false);
  const restart=await call(db,'start',2);assert.equal(restart.report.candidates,0);
});
test('program admission revocation epoch invalidates report and removes old rate',async()=>{
  const db=new DB();await call(db,'start',0);await call(db,'advance',1);await call(db,'advance',2);
  db.get('academy_program_admissions/program_1').admissionReportEpoch++;
  const status=await call(db,'status');assert.equal(status.current,false);
  assert.equal(status.report.complete,false);assert.equal(status.report.completionRatePercent,null);
});
test('a changed lesson completion epoch cancels a partial cohort scan',async()=>{
  const db=new DB();await call(db,'start',0);
  const key=M.cohortEpochId('course_1','cohort_1');
  db.put(`academy_completion_student_epochs/${key}`,{schemaVersion:1,
    institutionId:inst,recordId:key,courseId:'course_1',revision:1});
  await assert.rejects(call(db,'advance',1),/unit_rate_stale_restart_required/);
});
test('course revision and term revision invalidate the scanned ratio',async()=>{
  const db=new DB();await call(db,'start',0);
  db.get('academy_department_records/term_1').revision=2;
  await assert.rejects(call(db,'advance',1),/unit_rate_stale_restart_required/);
});
test('tampered scan audit is rejected without returning a percentage',async()=>{
  const db=new DB();await call(db,'start',0);
  const sid=M.id('course_1','unit_1','cohort_1',admin.uid);
  db.get(`academy_unit_cohort_rate_audit/${sid}_r1`).digest='not_a_sha';
  await assert.rejects(call(db,'status'),/unit_rate_audit_failed/);
});
test('forged duplicate membership ID fails closed rather than double count',async()=>{
  const db=new DB(1);
  db.put(`academy_department_memberships/${'f'.repeat(64)}`,{
    active:true,cohortId:'cohort_1',departmentId:'department_1',studentUid:'student_a',
    recordId:'enroll_student_a'});
  db.get('academy_department_cohort_counters/cohort_1').activeEnrolled=2;
  await call(db,'start',0);
  await assert.rejects(call(db,'advance',1),/unit_rate_membership_integrity_failed/);
});
test('roster counter mismatch fails closed instead of claiming full coverage',async()=>{
  const db=new DB(1);
  db.get('academy_department_cohort_counters/cohort_1').activeEnrolled=2;
  await call(db,'start',0);
  await assert.rejects(call(db,'advance',1),/unit_rate_roster_counter_mismatch/);
});
test('empty verified roster has null percent rather than a fabricated zero rate',async()=>{
  const db=new DB(0);await call(db,'start',0);
  const r=await call(db,'advance',1);
  assert.equal(r.report.complete,true);assert.equal(r.report.verifiedEnrolled,0);
  assert.equal(r.report.completionRatePercent,null);
});
test('unbounded cohorts are refused before reading individual students',async()=>{
  const db=new DB(0);
  db.get('academy_department_cohort_counters/cohort_1').activeEnrolled=10001;
  await assert.rejects(call(db,'start',0),/unit_rate_cohort_too_large/);
});
test('unknown unit and malformed request do not start any scan',async()=>{
  const db=new DB();await assert.rejects(R.runUnitCohortRate({db,auth:admin,
    input:{...input,unitId:'not_a_unit',action:'unitCohortRate',operation:'start',expectedRevision:0}}),/unit_not_found/);
  await assert.rejects(R.runUnitCohortRate({db,auth:admin,
    input:{...input,action:'unitCohortRate',operation:'recount'}}),/invalid_unit_rate_action/);
});

test('admin without explicit department approval grant is denied even for an empty cohort',async()=>{
  const db=new DB(0);
  db.docs.delete(`${base}/academy_department_access/${Dept.accessKey('department_1','admin_1')}`);
  await assert.rejects(call(db,'start',0),/department_permission_denied/);
});

test('large 26+ lesson unit probes one member and verifies missing proofs in bounded steps',async()=>{
  const db=new DB();
  for(let i=0;i<26;i++)db.put(`academy_catalog/lesson_${i}`,{
    recordId:`lesson_${i}`,parentId:'course_1',unitId:'unit_1',
    type:'lesson',status:'published',revision:1,institutionId:inst});
  let state=await call(db,'start',0);
  assert.equal(state.report.pageSize,1);
  for(let i=0;i<9&&!state.report.complete;i++)
    state=await call(db,'advance',state.report.revision);
  assert.equal(state.report.complete,true);
  assert.equal(state.report.completionRatePercent,50);
  assert.equal(state.report.candidates,3);
});

test('inactive old membership is never a denominator member',async()=>{
  const db=new DB(1);
  db.put(`academy_department_memberships/${'e'.repeat(64)}`,{
    active:false,cohortId:'cohort_1',departmentId:'department_1',
    studentUid:'student_old',recordId:'old_enroll'});
  await call(db,'start',0);
  const complete=await call(db,'advance',1);
  assert.equal(complete.report.candidates,1);
  assert.equal(complete.report.verifiedEnrolled,1);
  assert.equal(complete.report.completionRatePercent,100);
});
test('completed snapshot state with inconsistent totals is fail-closed even if the audit is resigned',async()=>{
  const db=new DB(1);await call(db,'start',0);await call(db,'advance',1);
  const sid=M.id('course_1','unit_1','cohort_1',admin.uid);
  const row=db.get(`academy_unit_cohort_rate_scans/${sid}`);
  row.completedCount=3;
  db.get(`academy_unit_cohort_rate_audit/${sid}_r2`).digest=L.digest(row);
  await assert.rejects(call(db,'status'),/unit_rate_integrity_failed/);
});

test('large unit counts approved lessons without requiring a student-created batch proof',async()=>{
  const H=require('../functions/academy_lesson_completion_logic.cjs');
  const db=new DB(2);
  for(let i=0;i<26;i++){
    const lessonId=`lesson_${String(i).padStart(4,'0')}`;
    db.put(`academy_catalog/${lessonId}`,{
      recordId:lessonId,parentId:'course_1',unitId:'unit_1',
      type:'lesson',status:'published',revision:2,institutionId:inst});
    const id=H.entryId('lesson','course_1',lessonId,'cohort_1',
      'enroll_student_b','student_b');
    const row={recordId:id,kind:'lesson',institutionId:inst,courseId:'course_1',
      lessonId,studentUid:'student_b',cohortId:'cohort_1',
      enrollmentRecordId:'enroll_student_b',lessonRevision:2,courseRevision:5,
      status:'approved',revision:1};
    db.put(`academy_lesson_completions/${id}`,row);
    db.put(`academy_lesson_completion_audit/${id}_r1`,{
      recordId:id,revision:1,digest:L.digest(row)});
  }
  let state=await call(db,'start',0);
  let witnessedPending=false;
  for(let step=0;step<12&&!state.report.complete;step++){
    state=await call(db,'advance',state.report.revision);
    witnessedPending||=state.report.verifyingOneStudent;
  }
  assert.equal(witnessedPending,true);
  assert.equal(state.report.complete,true);
  assert.equal(state.report.verifiedEnrolled,2);
  assert.equal(state.report.completedCount,2);
  assert.equal(state.report.completionRatePercent,100);
  assert.equal(JSON.stringify(state).includes('student_b'),false);
});
test('incomplete audited lesson is not counted; a tampered audit stops the entire rate',async()=>{
  const H=require('../functions/academy_lesson_completion_logic.cjs');
  const db=new DB(2);
  for(let i=0;i<26;i++)db.put(`academy_catalog/lesson_${i}`,{
    recordId:`lesson_${i}`,parentId:'course_1',unitId:'unit_1',
    type:'lesson',status:'published',revision:1,institutionId:inst});
  const lid='lesson_0';
  const id=H.entryId('lesson','course_1',lid,'cohort_1','enroll_student_b','student_b');
  const row={recordId:id,kind:'lesson',institutionId:inst,courseId:'course_1',
    lessonId:lid,studentUid:'student_b',cohortId:'cohort_1',
    enrollmentRecordId:'enroll_student_b',lessonRevision:1,courseRevision:5,
    status:'rejected',revision:1};
  db.put(`academy_lesson_completions/${id}`,row);
  db.put(`academy_lesson_completion_audit/${id}_r1`,{
    recordId:id,revision:1,digest:L.digest(row)});
  let state=await call(db,'start',0);
  for(let i=0;i<8&&!state.report.complete;i++)state=await call(db,'advance',state.report.revision);
  assert.equal(state.report.completionRatePercent,50);
  const tampered=new DB(2);
  for(let i=0;i<26;i++)tampered.put(`academy_catalog/lesson_${i}`,{
    recordId:`lesson_${i}`,parentId:'course_1',unitId:'unit_1',
    type:'lesson',status:'published',revision:1,institutionId:inst});
  tampered.put(`academy_lesson_completions/${id}`,row);
  tampered.put(`academy_lesson_completion_audit/${id}_r1`,{
    recordId:id,revision:1,digest:'wrong_receipt'});
  state=await call(tampered,'start',0);
  state=await call(tampered,'advance',state.report.revision); // approved student_a
  state=await call(tampered,'advance',state.report.revision); // pending student_b
  await assert.rejects(call(tampered,'advance',state.report.revision),
    /completion_audit_integrity_failed/);
});
