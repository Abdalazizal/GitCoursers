'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Z=require('node:zlib');
const Logic=require('../functions/academy_prerequisite_logic.cjs');
const S=require('../functions/academy_prerequisite_cohort_logic.cjs');
const XLSX=require('../functions/academy_prerequisite_cohort_xlsx.cjs');
const Compare=require('../functions/academy_prerequisite_cohort_compare.cjs');
const Background=require('../functions/academy_prerequisite_background.cjs');
const T=require('../functions/academy_prerequisite_transaction.cjs');
const Course=require('../functions/academy_course_progress_transaction.cjs');
const Cohort=require('../functions/academy_competency_cohort_transaction.cjs');
const Unit=require('../functions/academy_unit_cohort_rate_transaction.cjs');
const Quiz=require('../functions/academy_competency_cohort_transaction.cjs');
const Proof=require('../functions/academy_lesson_completion_transaction.cjs');
const Access=require('../functions/academy_prerequisite_access.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const L=require('../functions/academy_training_assignments_logic.cjs');
const inst='academy_inst',courseId='course_1',cohorts=['cohort_1','cohort_2'],
  policyId='pr_0123456789ABCDEFGHIJKL';
const admin={uid:'admin_1',token:{role:'admin',institutionId:inst,email_verified:true}};
const teacher={uid:'teacher_1',token:{role:'teacher',institutionId:inst,email_verified:true}};
const anc={course:{recordId:courseId,status:'published',revision:2,outline:[{id:'unit_1'}]},
  department:{recordId:'department_1'},program:{recordId:'program_1'},track:{recordId:'track_1'}};
Course.courseAncestry=async()=>anc;
Cohort.permission=async(_tx,_root,_anc,auth,right)=>{
  if(auth.token.role!=='admin')throw Error('permission_denied');
};
const guards={courseRevision:2,catalogEpoch:0,completionEpoch:0,
  enrollmentEpoch:0,admissionEpoch:0,activeCount:5,cohortRevision:2,
  termId:'term_1',termRevision:2};
Unit.readGuards=async()=>guards;
Quiz.epochRead=async()=>1;
Proof.employeeProof=async(_tx,_root,_auth,_anc,cohortId,uid)=>({
  enrollmentRecordId:D.enrollmentKey(anc.department.recordId,cohortId,uid)});
Access.sourcePassed=async()=>true;
class Query {
  constructor(db,path,filters=[],max=999,cursor=null){
    Object.assign(this,{db,path,filters,max,cursor,isQuery:true});}
  where(k,op,v){return new Query(this.db,this.path,[...this.filters,[k,op,v]],this.max,this.cursor);}
  orderBy(){return this;}
  startAfter(cursor){return new Query(this.db,this.path,this.filters,this.max,cursor);}
  limit(max){return new Query(this.db,this.path,this.filters,max,this.cursor);}
  async get(){return this.db.query(this);}
}
class FakeDB {
  constructor(){this.docs=new Map();}
  doc(path){const db=this,id=path.split('/').at(-1),parts=path.split('/');
    return {path,id,parent:parts.length>1?db.collection(parts.slice(0,-1).join('/')):null,
      collection:name=>db.collection(`${path}/${name}`)};}
  collection(path){const db=this,id=path.split('/').at(-1),parts=path.split('/');
    return {path,id,parent:parts.length>1?db.doc(parts.slice(0,-1).join('/')):null,
      doc:x=>db.doc(`${path}/${x}`),where:(k,o,v)=>new Query(db,path).where(k,o,v)};}
  collectionGroup(name){const db=this;return {where(k,op,v){return {limit(n){return {async get(){
    const docs=[...db.docs.keys()].filter(path=>path.split('/').at(-2)===name&&
      db.docs.get(path)[k]===v).slice(0,n).map(path=>db.snapshot(path));
    return {size:docs.length,docs};}};}};}};}
  put(path,data){this.docs.set(path,structuredClone(data));}
  snapshot(path){const row=this.docs.get(path);return row?{...this.doc(path),exists:true,
    ref:this.doc(path),data:()=>structuredClone(row)}:
    {...this.doc(path),exists:false,ref:this.doc(path)};}
  query(q){const docs=[...this.docs.entries()].filter(([path,row])=>
    path.startsWith(q.path+'/')&&!path.slice(q.path.length+1).includes('/')&&
    q.filters.every(([k,op,val])=>op==='=='&&row[k]===val)&&
    (!q.cursor||path.split('/').at(-1)>q.cursor)).sort((a,b)=>a[0].localeCompare(b[0]))
    .slice(0,q.max).map(([path])=>this.snapshot(path));return {size:docs.length,docs};}
  async runTransaction(callback){const writes=[],tx={
    get:async ref=>ref.isQuery?this.query(ref):this.snapshot(ref.path),
    set:(ref,row)=>writes.push(['set',ref.path,row]),
    create:(ref,row)=>writes.push(['create',ref.path,row]),
  };const result=await callback(tx);
    for(const [kind,path]of writes)if(kind==='create'&&this.docs.has(path))
      throw Error('duplicate_create');
    for(const [,path,data]of writes)this.put(path,data);
    return result;}
}
function setup(){const db=new FakeDB(),row={...Logic.profile({title:'الدرس المشروط',
  targetType:'lesson',targetId:'lesson_2',conditions:[{type:'lesson',id:'lesson_1'}],
  strategy:'all',effect:'block'}),policyId,institutionId:inst,courseId,
  status:'published',revision:3,ownerUid:teacher.uid,reviewerUid:admin.uid,
  createdAt:1,updatedAt:1};
  db.put(`institutions/${inst}/academy_prerequisite_policies/${policyId}`,row);
  db.put(`institutions/${inst}/academy_prerequisite_audit/${policyId}_r3`,
    {policyId,revision:3,digest:Logic.digest(row)});
  for(const cohortId of cohorts)for(let i=0;i<5;i++){
    const uid=`student_${cohortId}_${i}`,id=D.enrollmentKey(anc.department.recordId,cohortId,uid);
    db.put(`institutions/${inst}/academy_department_memberships/${id}`,
      {recordId:id,cohortId,studentUid:uid,active:true,departmentId:anc.department.recordId});
  }
  return db;}
const now=()=>new Date('2026-11-22T15:00:00Z');
const call=(db,action,extra={},auth=admin)=>T.run({db,auth,serverTimestamp:()=>12345,now,
  input:{institutionId:inst,courseId,action,...extra}});
async function scan(db,cohortId){let result=await call(db,'cohortStart',{
    cohortId,policyId,expectedRevision:0});
  for(let i=0;i<5&&!result.report.complete;i++){
    result=await call(db,'cohortAdvance',{cohortId,policyId,
      expectedRevision:result.report.revision});}
  return result;}

test('policy background flag opt in requires admin, expected revision and a live scan',async()=>{
  const db=setup();
  await assert.rejects(call(db,'cohortBackgroundSet',{policyId,cohortId:cohorts[0],
    backgroundEnabled:true,expectedRevision:0}),/not_active/);
  const started=await call(db,'cohortStart',{policyId,cohortId:cohorts[0],expectedRevision:0});
  assert.equal(started.report.backgroundEnabled,false);
  await assert.rejects(call(db,'cohortBackgroundSet',{policyId,cohortId:cohorts[0],
    backgroundEnabled:true,expectedRevision:started.report.revision},teacher),/permission_denied/);
  await assert.rejects(call(db,'cohortBackgroundSet',{policyId,cohortId:cohorts[0],
    backgroundEnabled:true,expectedRevision:999}),/revision_conflict/);
  const res=await call(db,'cohortBackgroundSet',{policyId,cohortId:cohorts[0],
    backgroundEnabled:true,expectedRevision:started.report.revision});
  assert.equal(res.report.backgroundEnabled,true);
  const id=S.key(inst,courseId,policyId,cohorts[0],admin.uid),
    row=db.snapshot(`institutions/${inst}/academy_prerequisite_cohort_scans/${id}`).data(),
    audit=db.snapshot(`institutions/${inst}/academy_prerequisite_cohort_audit/${id}_r2`).data();
  assert.equal(audit.digest,L.digest(row));
});
test('background worker completes opt-in scan and disables itself',async()=>{
  const db=setup(),started=await call(db,'cohortStart',{
    policyId,cohortId:cohorts[0],expectedRevision:0,backgroundEnabled:true});
  assert.equal(started.report.backgroundEnabled,true);
  const result=await Background.tick({db,maxJobs:1,steps:6,now,stamp:()=>12345,
    fetchUser:async uid=>({uid,disabled:false,emailVerified:true,
      customClaims:{role:'admin',institutionId:inst}})});
  assert.equal(result.completed,1);assert.equal(result.advanced,5);assert.equal(result.paused,0);
  const status=await call(db,'cohortStatus',{policyId,cohortId:cohorts[0]});
  assert.equal(status.report.complete,true);assert.equal(status.report.backgroundEnabled,false);
});
test('background task pauses with audited reason if principal revoked',async()=>{
  const db=setup();await call(db,'cohortStart',{
    policyId,cohortId:cohorts[0],expectedRevision:0,backgroundEnabled:true});
  const result=await Background.tick({db,maxJobs:1,steps:2,now,stamp:()=>12345,
    fetchUser:async uid=>({uid,emailVerified:true,disabled:true,
      customClaims:{role:'admin',institutionId:inst}})});
  assert.equal(result.paused,1);
  const status=await call(db,'cohortStatus',{policyId,cohortId:cohorts[0]});
  assert.equal(status.report.backgroundEnabled,false);
  assert.equal(status.report.backgroundError,'prerequisite_background_identity_revoked');
});
test('comparison does not publish unfinished or stale cohorts',async()=>{
  const db=setup();await scan(db,cohorts[0]);
  const reply=await call(db,'cohortCompare',{policyId,cohortIds:cohorts});
  assert.equal(reply.complete,false);assert.equal(reply.items[0].satisfied,5);
  assert.equal(reply.items[1].eligible,undefined);
  await assert.rejects(call(db,'cohortCompareExport',{policyId,cohortIds:cohorts}),
    /not_publishable/);
});
test('complete comparison checks each independent audited report',async()=>{
  const db=setup();await scan(db,cohorts[0]);await scan(db,cohorts[1]);
  const reply=await call(db,'cohortCompare',{policyId,cohortIds:cohorts});
  assert.equal(reply.complete,true);assert.equal(reply.items.length,2);
  assert.equal(reply.items[1].satisfiedRate,100);
  assert.ok(!JSON.stringify(reply).includes('student_'));
  const res=await call(db,'cohortCompareExport',{policyId,cohortIds:cohorts});
  assert.equal(Buffer.from(res.xlsxBase64,'base64').subarray(0,4).toString('hex'),'504b0304');
  const path=`institutions/${inst}/academy_prerequisite_cohort_audit/${S.key(inst,courseId,policyId,cohorts[1],admin.uid)}_r6`;
  db.docs.get(path).digest='wrong';
  await assert.rejects(call(db,'cohortCompare',{policyId,cohortIds:cohorts}),/audit_failed/);
});
test('comparison denies teacher, duplicate cohorts, scoped policy and small groups',async()=>{
  const db=setup();
  await assert.rejects(call(db,'cohortCompare',{policyId,cohortIds:cohorts},teacher),/permission_denied/);
  await assert.rejects(call(db,'cohortCompare',{policyId,cohortIds:[cohorts[0],cohorts[0]]}),
    /duplicate_cohort/);
  const bad=db.docs.get(`institutions/${inst}/academy_prerequisite_policies/${policyId}`);
  bad.cohortId=cohorts[0];
  db.docs.get(`institutions/${inst}/academy_prerequisite_audit/${policyId}_r3`).digest=Logic.digest(bad);
  await assert.rejects(call(db,'cohortCompare',{policyId,cohortIds:cohorts}),/general_published_policy/);
  const small={status:'completed',complete:true,stale:false,privacySuppressed:true,
    eligible:null,processed:2,expectedActiveCount:2};
  assert.equal(Compare.safe(small,cohorts[0]).eligible,undefined);
});
test('XLSX individual completed aggregate export, no student PII, and safe XML',async()=>{
  const db=setup();await scan(db,cohorts[0]);
  const ret=await call(db,'cohortExportXlsx',{policyId,cohortId:cohorts[0]});
  const zip=Buffer.from(ret.xlsxBase64,'base64');
  assert.equal(zip.toString('utf8',0,2),'PK');
  assert.ok(zip.length>1200);assert.ok(!zip.toString('utf8').includes('student_'));
  const workbook=XLSX.workbook([[['x','y'],['=1+1','<malicious>']],
    [['a','b'],['ok','good']]]);
  assert.equal(workbook.toString('utf8',0,2),'PK');
  assert.ok(XLSX.xml('<abc>&"').includes('&lt;abc&gt;&amp;&quot;'));
  assert.throws(()=>XLSX.fromReport({complete:false,eligible:8},
    {courseId,cohortId:cohorts[0],policyId}),/not_publishable/);
});
test('manual report source remains compatible with background updates and exports',async()=>{
  const db=setup();let reply=await call(db,'cohortStart',{
    policyId,cohortId:cohorts[0],expectedRevision:0});
  reply=await call(db,'cohortBackgroundSet',{policyId,cohortId:cohorts[0],
    expectedRevision:reply.report.revision,backgroundEnabled:true});
  reply=await call(db,'cohortBackgroundSet',{policyId,cohortId:cohorts[0],
    expectedRevision:reply.report.revision,backgroundEnabled:false});
  assert.equal(reply.report.backgroundEnabled,false);
  for(let i=0;i<5;i++){
    reply=await call(db,'cohortAdvance',{policyId,cohortId:cohorts[0],
      expectedRevision:reply.report.revision});}
  assert.equal(reply.report.complete,true);
  assert.equal((await call(db,'cohortExport',{policyId,cohortId:cohorts[0]})).scope,
    'completed_full_roster_aggregate_only');
});
test('manual scan retains short TTL while explicitly enabled background scan gets bounded continuation window',async()=>{
  const db=setup(),manual=await call(db,'cohortStart',{
    policyId,cohortId:cohorts[0],expectedRevision:0});
  const manualId=S.key(inst,courseId,policyId,cohorts[0],admin.uid);
  const m=db.snapshot(`institutions/${inst}/academy_prerequisite_cohort_scans/${manualId}`).data();
  assert.equal(m.expiresAt-now().getTime(),S.MANUAL_TTL_MS);
  const automatic=await call(db,'cohortStart',{
    policyId,cohortId:cohorts[1],expectedRevision:0,backgroundEnabled:true});
  const autoId=S.key(inst,courseId,policyId,cohorts[1],admin.uid);
  const a=db.snapshot(`institutions/${inst}/academy_prerequisite_cohort_scans/${autoId}`).data();
  assert.equal(a.expiresAt-now().getTime(),S.TTL_MS);
  assert.equal(automatic.report.backgroundEnabled,true);
  const toggled=await call(db,'cohortBackgroundSet',{
    policyId,cohortId:cohorts[0],expectedRevision:manual.report.revision,backgroundEnabled:true});
  const m2=db.snapshot(`institutions/${inst}/academy_prerequisite_cohort_scans/${manualId}`).data();
  assert.equal(m2.expiresAt-now().getTime(),S.TTL_MS);
  assert.equal(toggled.report.backgroundEnabled,true);
});
test('small cohorts cannot expose roster size or student identifiers through interim progress',()=>{
  const profile={recordId:S.key(inst,courseId,policyId,cohorts[0],admin.uid),
    institutionId:inst,courseId,policyId,cohortId:cohorts[0],actorUid:admin.uid,
    status:'scanning',revision:1,policyRevision:1,policyDigest:'f'.repeat(64),
    ...guards,quizEvidenceEpoch:1,activeCount:4,processed:2,eligible:2,excludedUnadmitted:0,
    satisfied:2,blocked:0,waived:0,advisory:0,pages:2,cursor:'a'.repeat(64),
    expiresAt:now().getTime()+S.TTL_MS,completedAtUtc:null,backgroundEnabled:true};
  S.validate(profile,profile.recordId,inst,courseId,policyId,cohorts[0],admin.uid);
  const visible=S.publicState(profile,true);
  assert.equal(visible.processed,null);
  assert.equal(visible.expectedActiveCount,null);
  assert.equal(visible.eligible,null);
  assert.equal(visible.backgroundEnabled,true);
});
