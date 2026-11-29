'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {Readable}=require('node:stream');
const crypto=require('node:crypto');
const E=require('../functions/academy_competency_evidence_logic.cjs');
const T=require('../functions/academy_competency_evidence_transaction.cjs');
const R=require('../functions/academy_competency_rubric_logic.cjs');
const G=require('../functions/academy_competencies_logic.cjs');
const C=require('../functions/academy_course_progress_transaction.cjs');
const Skill=require('../functions/academy_competencies_transaction.cjs');
const Enroll=require('../functions/academy_training_assignments_transaction.cjs');
const Proof=require('../functions/academy_lesson_completion_transaction.cjs');
const Prereq=require('../functions/academy_unit_prerequisites.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const Dept=require('../functions/academy_department_enterprise_transaction.cjs');
const inst='academy_inst',root=`institutions/${inst}`;
const admin={uid:'admin_1',token:{role:'admin',institutionId:inst,email_verified:true}};
const student={uid:'student_a',token:{role:'student',institutionId:inst,email_verified:true}};
const second={uid:'student_b',token:{role:'student',institutionId:inst,email_verified:true}};
const teacher={uid:'teacher_1',token:{role:'teacher',institutionId:inst,email_verified:true}};
const anc={course:{recordId:'course_1',lastEditorUid:'teacher_1'},
  department:{recordId:'department_1'}};
const skill={competencyId:'skill_1',status:'published',revision:3,
  lessonIds:['lesson_1'],rubric:[{id:'criterion_1',weight:100}],quizIds:['quiz_1']};
C.courseAncestry=async()=>anc;
Skill.record=async()=>skill;
Enroll.learner=async(_tx,_ctx,auth)=>({proof:{enrollmentRecordId:`enroll_${auth.uid}`}});
Proof.employeeProof=async(_tx,_root,_auth,_anc,_cohort,uid)=>({enrollmentRecordId:`enroll_${uid}`});
Prereq.assertLessonUnlocked=async()=>{};
class Query{
  constructor(path,filters=[],cursor=null,n=1000){Object.assign(this,{path,filters,cursor,n,isQuery:true});}
  where(field,op,value){return new Query(this.path,[...this.filters,{field,op,value}],this.cursor,this.n);}
  orderBy(f){assert.equal(f,'__name__');return this;}
  startAfter(cursor){return new Query(this.path,this.filters,cursor,this.n);}
  limit(n){return new Query(this.path,this.filters,this.cursor,n);}
}
class DB{
  constructor(){this.docs=new Map();this.put(`${root}/academy_catalog/lesson_1`,{
    recordId:'lesson_1',parentId:'course_1',status:'published',type:'lesson'});
    for(const user of [admin,teacher])this.put(`${root}/academy_department_access/${Dept.accessKey('department_1',user.uid)}`,
      {departmentId:'department_1',userUid:user.uid,active:true,rights:['view','edit','approve']});}
  put(p,value){this.docs.set(p,structuredClone(value));}
  doc(path){return {path,id:path.split('/').at(-1),collection:n=>this.collection(`${path}/${n}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id}`),where:(f,o,v)=>new Query(path).where(f,o,v)};}
  query(q){const items=[...this.docs.entries()].filter(([p,v])=>p.startsWith(q.path+'/')&&
    !p.slice(q.path.length+1).includes('/')&&(!q.cursor||p.split('/').at(-1)>q.cursor)&&
    q.filters.every(f=>f.op==='=='&&v[f.field]===f.value))
    .sort(([a],[b])=>a.localeCompare(b)).slice(0,q.n)
    .map(([p,v])=>({id:p.split('/').at(-1),data:()=>structuredClone(v)}));
    return {docs:items,size:items.length};}
  async runTransaction(fn){const writes=[];const tx={
    get:async r=>r.isQuery?this.query(r):this.docs.has(r.path)?
      {exists:true,data:()=>structuredClone(this.docs.get(r.path))}:{exists:false},
    create:(r,v)=>writes.push(['create',r.path,v]),
    set:(r,v)=>writes.push(['set',r.path,v])};
    const out=await fn(tx);
    for(const [op,p]of writes)if(op==='create'&&this.docs.has(p))throw Error('duplicate_write');
    for(const [,p,v]of writes)this.put(p,v);
    return out;}
}
const bytes=Buffer.from('%PDF-1.4\n1 0 obj\n<</Type/Catalog>>\nendobj\ntrailer\n%%EOF');
const sha=crypto.createHash('sha256').update(bytes).digest('hex');
const id='ev_0123456789ABCDEFGHIJKL';
const base={institutionId:inst,courseId:'course_1',competencyId:'skill_1',cohortId:'cohort_1'};
function storage(){let metadata={contentType:'application/pdf',size:String(bytes.length),
  metadata:{ownerUid:student.uid,sha256:sha,firebasestoragedownloadtokens:'x'}};
  const file={getMetadata:async()=>[metadata],
    setMetadata:async patch=>{metadata={...metadata,metadata:{...metadata.metadata,
      ...patch.metadata}};},createReadStream:()=>Readable.from([bytes]),
    getSignedUrl:async()=>['https://signed.example/evidence?exp=120']};
  return {bucket:()=>({file:()=>file}),file,metadata:()=>metadata};}
const call=(db,storage,auth,action,rest={})=>T.run({db,storage,auth,
  serverTimestamp:()=>123,now:()=>new Date('2026-11-22T12:00:00Z'),
  input:{...base,action,...rest}});
async function prepare(db,st){return call(db,st,student,'evidencePrepare',{
  evidenceId:id,criterionId:'criterion_1',mimeType:'application/pdf',
  filename:'research.pdf',description:'تقرير عن تنفيذ مهارة الحل بصورة عملية',
  sizeBytes:bytes.length,sha256:sha});}
function approvedAntivirusFixture(db){
  const scan={recordId:id,institutionId:inst,generation:'15',sha256:sha,
    status:'clean',engine:'clamav_clamd',scannedAtUtc:'2026-11-22T11:55:00Z'};
  db.put(`${root}/academy_competency_malware_scans/${id}`,scan);
  db.put(`${root}/academy_competency_malware_scans_audit/${id}`,
    {recordId:id,status:'clean',digest:G.digest(scan)});
}

test('strict evidence metadata, signed ID, MIME, digest and CSV injection barriers',async()=>{
  assert.equal(E.MAX_BYTES,6*1024*1024);
  assert.equal(E.headType(bytes.subarray(0,32),bytes.subarray(-32)),'application/pdf');
  assert.equal(E.headType(Buffer.from('not-pdf'),bytes),null);
  assert.throws(()=>E.details({evidenceId:id,filename:'../bad.pdf'}),/invalid_competency/);
  assert.throws(()=>E.details({evidenceId:id,filename:'x.exe'}),/invalid_competency/);
  assert.throws(()=>R.scores({...skill,rubric:[{id:'criterion_1',weight:100}]},[{
    criterionId:'criterion_1',score:80,evidenceQuizId:'quiz_1',evidenceId:'../x',
    feedback:'هنا توضيح كافٍ لتقييم المعيار'}]),/invalid_rubric_evidence_reference/);
  const source=R.scores({...skill,rubric:[{id:'criterion_1',weight:100}]},[{
    criterionId:'criterion_1',score:80,evidenceQuizId:'quiz_1',evidenceId:id,
    feedback:'هنا توضيح كافٍ لتقييم المعيار'}]);
  assert.equal(source[0].evidenceId,id);
  assert.ok(E.csv([{cohortId:'one',studentUid:'=HYPERLINK(1)',criterionId:'r',
    filename:'x.pdf',status:'approved',revision:4}]).includes("'=HYPERLINK(1)"));
});
test('student-owned file lifecycle validates storage bytes and independent review',async()=>{
  const db=new DB(),st=storage();const first=await prepare(db,st);
  approvedAntivirusFixture(db);
  assert.equal(first.item.status,'reserved');
  assert.equal(first.path,`academy_competency_evidence/${inst}/${id}`);
  await assert.rejects(call(db,st,second,'evidenceFinalize',{
    evidenceId:id,expectedRevision:1}),/permission_denied/);
  const final=await call(db,st,student,'evidenceFinalize',{
    evidenceId:id,expectedRevision:1});
  assert.equal(final.item.status,'uploaded');
  assert.equal(st.metadata().metadata.firebasestoragedownloadtokens,null);
  const sent=await call(db,st,student,'evidenceSubmit',{
    evidenceId:id,expectedRevision:2});
  assert.equal(sent.item.status,'submitted');
  await assert.rejects(call(db,st,student,'evidenceReview',{
    evidenceId:id,expectedRevision:3,accept:true}),/transition_denied/);
  const granted=await call(db,st,teacher,'evidenceReview',{
    evidenceId:id,expectedRevision:3,accept:true});
  assert.equal(granted.item.status,'approved');
  const listing=await call(db,st,student,'evidenceList');
  assert.equal(listing.items.length,1);assert.equal(listing.items[0].status,'approved');
  assert.equal((await call(db,st,student,'evidencePreview',{evidenceId:id})).expiresInSeconds,120);
  const rowPath=`${root}/academy_competency_evidence/${id}`;
  db.docs.get(rowPath).description='tampered';
  await assert.rejects(call(db,st,student,'evidenceList'),/audit_failed/);
});
test('forged upload bytes never promote reserved evidence',async()=>{
  const db=new DB(),st=storage();await prepare(db,st);
  st.file.createReadStream=()=>Readable.from([Buffer.from('malicious content disguised as PDF')]);
  await assert.rejects(call(db,st,student,'evidenceFinalize',{
    evidenceId:id,expectedRevision:1}),/integrity_failed/);
  assert.equal(db.docs.get(`${root}/academy_competency_evidence/${id}`).status,'reserved');
});
test('permissions, rejection reason, optimistic revisions and no double approval',async()=>{
  const db=new DB(),st=storage();await prepare(db,st);
  approvedAntivirusFixture(db);
  await call(db,st,student,'evidenceFinalize',{evidenceId:id,expectedRevision:1});
  await call(db,st,student,'evidenceSubmit',{evidenceId:id,expectedRevision:2});
  await assert.rejects(call(db,st,teacher,'evidenceReview',{
    evidenceId:id,expectedRevision:3,accept:false,reason:'short'}),/reason_required/);
  const refused=await call(db,st,teacher,'evidenceReview',{
    evidenceId:id,expectedRevision:3,accept:false,reason:'هذا الملف لا يثبت المعيار بصورة كافية'});
  assert.equal(refused.item.status,'rejected');
  await assert.rejects(call(db,st,teacher,'evidenceReview',{
    evidenceId:id,expectedRevision:3,accept:true}),/revision_conflict|transition_denied/);
  db.docs.delete(`${root}/academy_department_access/${Dept.accessKey('department_1',teacher.uid)}`);
  await assert.rejects(call(db,st,teacher,'evidenceList'),/department_permission_denied/);
});
test('token bearer URLs fail closed even for valid students',async()=>{
  const db=new DB(),st=storage();await prepare(db,st);
  approvedAntivirusFixture(db);
  await call(db,st,student,'evidenceFinalize',{evidenceId:id,expectedRevision:1});
  st.metadata().metadata.firebasestoragedownloadtokens='leaked';
  await assert.rejects(call(db,st,student,'evidencePreview',{evidenceId:id}),/integrity_failed/);
});

test('V6.49 transactional quota prevents more than 20 reservations for one student criterion',async()=>{
  const db=new DB(),st=storage();
  for(let n=1;n<=20;n++){
    const next='ev_'+String(n).padStart(22,'0');
    const out=await call(db,st,student,'evidencePrepare',{
      evidenceId:next,criterionId:'criterion_1',mimeType:'application/pdf',
      filename:`work${n}.pdf`,description:'تقرير واضح عن تنفيذ مهارة الطالب عمليًا',
      sizeBytes:bytes.length,sha256:sha});
    assert.equal(out.item.status,'reserved');
  }
  await assert.rejects(call(db,st,student,'evidencePrepare',{
    evidenceId:'ev_'+String(21).padStart(22,'0'),criterionId:'criterion_1',
    filename:'work21.pdf',description:'تقرير عن تنفيذ معيار إتقان محدد',
    mimeType:'application/pdf',sizeBytes:bytes.length,sha256:sha}),
  /competency_evidence_limit_reached/);
  assert.equal(db.docs.get(`${root}/academy_competency_evidence_quotas/${
    E.quotaKey('course_1','skill_1','cohort_1','criterion_1',student.uid)}`).reservedCount,20);
});
test('V6.50 per-criterion quota is private and enforces daily and lifetime protections',async()=>{
  const db=new DB(),st=storage();
  const empty=await call(db,st,student,'evidenceQuota',{criterionId:'criterion_1'});
  assert.deepEqual([empty.activeReservations,empty.availableSlots,empty.dailyRemaining],
    [0,20,25]);
  await assert.rejects(call(db,st,teacher,'evidenceQuota',{criterionId:'criterion_1'}),
    /permission_denied/);
  await prepare(db,st);
  const used=await call(db,st,student,'evidenceQuota',{criterionId:'criterion_1'});
  assert.deepEqual([used.activeReservations,used.availableSlots,used.dailyRemaining],
    [1,19,24]);
  const quotaPath=`${root}/academy_competency_evidence_quotas/${
    E.quotaKey('course_1','skill_1','cohort_1','criterion_1',student.uid)}`;
  const quota=db.docs.get(quotaPath);quota.dailyReservations=25;
  await assert.rejects(call(db,st,student,'evidencePrepare',{
    evidenceId:'ev_0000000000000000000001',criterionId:'criterion_1',
    mimeType:'application/pdf',filename:'other.pdf',description:'عمل تطبيقي موثق للمعيار',
    sizeBytes:bytes.length,sha256:sha}),/daily_limit/);
  quota.dailyReservations=1;quota.totalReservations=1000;
  await assert.rejects(call(db,st,student,'evidencePrepare',{
    evidenceId:'ev_0000000000000000000002',criterionId:'criterion_1',
    mimeType:'application/pdf',filename:'other.pdf',description:'عمل تطبيقي موثق للمعيار',
    sizeBytes:bytes.length,sha256:sha}),/lifetime_limit/);
});
