'use strict';
/** Deterministic Firestore transaction simulation; does not replace emulator tests. */
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Logic=require('../functions/academy_prerequisite_logic.cjs');
const T=require('../functions/academy_prerequisite_transaction.cjs');
const Course=require('../functions/academy_course_progress_transaction.cjs');
const Cohort=require('../functions/academy_competency_cohort_transaction.cjs');
const Unit=require('../functions/academy_unit_cohort_rate_transaction.cjs');
const QuizEpoch=require('../functions/academy_competency_cohort_transaction.cjs');
const Proof=require('../functions/academy_lesson_completion_transaction.cjs');
const Access=require('../functions/academy_prerequisite_access.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const Inst='academy_inst',courseId='course_1',cohort='cohort_1',
  pid='pr_0123456789ABCDEFGHIJKL';
const admin={uid:'admin_1',token:{institutionId:Inst,role:'admin',email_verified:true}},
  editor={uid:'teacher_1',token:{institutionId:Inst,role:'teacher',email_verified:true}};
const anc={course:{recordId:courseId,revision:2,status:'published',
  outline:[{id:'unit_1'}],lastEditorUid:editor.uid},
  department:{recordId:'department_1'},discipline:{recordId:'discipline_1'},
  program:{recordId:'program_1'},track:{recordId:'track_1'}};
Course.courseAncestry=async()=>anc;
Cohort.permission=async(_tx,_root,_anc,auth,right)=>{
  if(auth.token.role==='student'||right==='approve'&&auth.token.role!=='admin')
    throw Error('permission_denied');
};
const qGuards={courseRevision:2,catalogEpoch:0,completionEpoch:0,
  enrollmentEpoch:0,admissionEpoch:0,activeCount:5,cohortRevision:2,
  termId:'term_1',termRevision:2};
Unit.readGuards=async()=>qGuards;
QuizEpoch.epochRead=async()=>1;
Proof.employeeProof=async(_tx,_root,_auth,_anc,_cohort,uid)=>({
  enrollmentRecordId:D.enrollmentKey(anc.department.recordId,cohort,uid)});
Access.sourcePassed=async()=>true;
class Query {
  constructor(db,path,filters=[],cap=999,cursor=null){
    Object.assign(this,{db,path,filters,cap,cursor,isQuery:true});}
  where(f,o,v){return new Query(this.db,this.path,[...this.filters,[f,o,v]],this.cap,this.cursor);}
  orderBy(){return this;}
  startAfter(value){return new Query(this.db,this.path,this.filters,this.cap,value);}
  limit(value){return new Query(this.db,this.path,this.filters,value,this.cursor);}
}
class FakeDB {
  constructor(){this.docs=new Map();}
  doc(path){const db=this;return {path,id:path.split('/').at(-1),
    collection:name=>db.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id}`),
    where:(f,o,v)=>new Query(this,path).where(f,o,v)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  snap(path){const row=this.docs.get(path);return row?{
    id:path.split('/').at(-1),exists:true,data:()=>structuredClone(row)}:{exists:false};}
  query(q){const docs=[...this.docs.entries()].filter(([path,row])=>
    path.startsWith(q.path+'/')&&!path.slice(q.path.length+1).includes('/')&&
    q.filters.every(([f,o,v])=>o==='=='&&row[f]===v)&&
    (!q.cursor||path.split('/').at(-1)>q.cursor))
    .sort((a,b)=>a[0].localeCompare(b[0])).slice(0,q.cap)
    .map(([path,row])=>({id:path.split('/').at(-1),exists:true,
      data:()=>structuredClone(row)}));return {size:docs.length,docs};}
  async runTransaction(fn){const writes=[];const tx={
    get:async ref=>ref.isQuery?this.query(ref):this.snap(ref.path),
    set:(ref,row)=>writes.push(['set',ref.path,row]),
    create:(ref,row)=>writes.push(['create',ref.path,row])};
    const result=await fn(tx);
    for(const [kind,path]of writes)if(kind==='create'&&this.docs.has(path))
      throw Error('fake_duplicate_create');
    for(const [,path,row]of writes)this.put(path,row);
    return result;
  }
  seedPolicy(row){
    this.put(`institutions/${Inst}/academy_prerequisite_policies/${row.policyId}`,row);
    this.put(`institutions/${Inst}/academy_prerequisite_audit/${row.policyId}_r${row.revision}`,
      {policyId:row.policyId,revision:row.revision,digest:Logic.digest(row)});
  }
}
function createDB(){const db=new FakeDB();
  for(const id of ['lesson_1','lesson_2','lesson_3','lesson_4']){
    db.put(`institutions/${Inst}/academy_catalog/${id}`,{
      recordId:id,institutionId:Inst,type:'lesson',parentId:courseId,
      status:'published',revision:2,unitId:'unit_1'});
  }return db;}
const profile=(targetId='lesson_2',from='lesson_1')=>({
  title:'شروط استيفاء الدرس',targetType:'lesson',targetId,
  conditions:[{type:'lesson',id:from}],strategy:'all',effect:'block'});
const ctx=(db,action,auth,extra={})=>T.run({db,auth,now:()=>new Date('2026-11-22T12:00:00Z'),
  serverTimestamp:()=>1234,input:{action,institutionId:Inst,courseId,...extra}});
test('atomic preview is read-only; create draft writes policy and audited receipt',async()=>{
  const db=createDB(),items=[{policyId:pid,profile:profile()}],before=db.docs.size;
  const preview=await ctx(db,'batchPreview',editor,{items});
  assert.equal(preview.previewOnly,true);assert.equal(preview.valid,1);
  assert.equal(db.docs.size,before);
  const reply=await ctx(db,'batchCreateDrafts',editor,{items});
  assert.equal(reply.atomic,true);assert.equal(reply.created,1);
  const row=db.snap(`institutions/${Inst}/academy_prerequisite_policies/${pid}`).data();
  assert.equal(row.status,'draft');assert.equal(row.reviewerUid,null);
  assert.equal(db.snap(`institutions/${Inst}/academy_prerequisite_audit/${pid}_r1`).data().digest,
    Logic.digest(row));
  await assert.rejects(ctx(db,'batchCreateDrafts',editor,{items}),/batch_policy_id_exists/);
});
test('batch creation refuses one invalid source without writing the other',async()=>{
  const db=createDB(),before=db.docs.size;
  const items=[{policyId:pid,profile:profile()},
    {policyId:'pr_ABCDEFGHIJKL0123456789',profile:profile('lesson_3','missing_1')}];
  await assert.rejects(ctx(db,'batchCreateDrafts',editor,{items}),/source_unpublished/);
  assert.equal(db.docs.size,before);
});
test('admin batch retirement writes audited revision and fails closed on stale revision',async()=>{
  const db=createDB(),row={...Logic.profile(profile()),policyId:pid,
    institutionId:Inst,courseId,status:'published',revision:3,
    ownerUid:editor.uid,reviewerUid:admin.uid,createdAt:11,updatedAt:11};
  db.seedPolicy(row);
  await assert.rejects(ctx(db,'batchRetire',editor,{reason:'قرار إيقاف معتمد',
    items:[{policyId:pid,expectedRevision:3}]}),/reason_required|permission_denied/);
  await assert.rejects(ctx(db,'batchRetire',admin,{reason:'قرار إيقاف معتمد',
    items:[{policyId:pid,expectedRevision:2}]}),/retire_conflict/);
  const reply=await ctx(db,'batchRetire',admin,{reason:'قرار إيقاف معتمد',
    items:[{policyId:pid,expectedRevision:3}]});
  assert.equal(reply.retired,1);
  const updated=db.snap(`institutions/${Inst}/academy_prerequisite_policies/${pid}`).data();
  assert.equal(updated.status,'retired');
  assert.equal(db.snap(`institutions/${Inst}/academy_prerequisite_audit/${pid}_r4`).data().digest,
    Logic.digest(updated));
});
test('complete multi-step roster scan releases only whole cohort aggregate',async()=>{
  const db=createDB(),row={...Logic.profile(profile()),policyId:pid,
    institutionId:Inst,courseId,status:'published',revision:3,
    ownerUid:editor.uid,reviewerUid:admin.uid,createdAt:11,updatedAt:11};
  db.seedPolicy(row);
  for(let i=0;i<5;i++){
    const uid=`student_${i}`,recordId=D.enrollmentKey(anc.department.recordId,cohort,uid);
    db.put(`institutions/${Inst}/academy_department_memberships/${recordId}`,{
      recordId,cohortId:cohort,studentUid:uid,active:true,
      departmentId:anc.department.recordId});
  }
  let reply=await ctx(db,'cohortStart',admin,{policyId:pid,cohortId:cohort,
    expectedRevision:0});
  assert.equal(reply.report.eligible,null);
  for(let i=0;i<5;i++){
    reply=await ctx(db,'cohortAdvance',admin,{policyId:pid,cohortId:cohort,
      expectedRevision:reply.report.revision});
    if(i<4)assert.equal(reply.report.satisfied,null);
  }
  assert.equal(reply.report.complete,true);
  assert.equal(reply.report.satisfied,5);
  assert.equal(reply.report.satisfiedRate,100);
  assert.equal(reply.report.blocked,0);
  assert.ok((await ctx(db,'cohortExport',admin,{policyId:pid,cohortId:cohort})).csv.includes('الطلاب المعتمدون'));
  const previous=await ctx(db,'cohortStatus',admin,{policyId:pid,cohortId:cohort});
  assert.equal(previous.current,true);
  await assert.rejects(ctx(db,'cohortAdvance',admin,{policyId:pid,cohortId:cohort,
    expectedRevision:reply.report.revision}),/scan_completed/);
});
test('cohort scanner not exposed to students',async()=>{
  await assert.rejects(T.run({db:null,auth:{uid:'student_a',token:{role:'student',institutionId:Inst}},
    input:{action:'cohortStart',institutionId:Inst,courseId,policyId:pid,
      cohortId:cohort,expectedRevision:0}}),/permission_denied/);
});
