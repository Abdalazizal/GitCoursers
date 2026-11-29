'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_training_assignments_logic.cjs');
const H=require('../functions/academy_lesson_completion_logic.cjs');
const G=require('../functions/academy_unit_availability_logic.cjs');
const B=require('../functions/academy_completion_batch_logic.cjs');
const M=require('../functions/academy_unit_batch_proof_logic.cjs');
const Prereq=require('../functions/academy_unit_prerequisites.cjs');
const T=require('../functions/academy_training_assignments_transaction.cjs');
const C=require('../functions/academy_course_progress_transaction.cjs');
// Only admission/ancestry are fixture substitutes. The entire production batch
// transaction, immutable receipts and prerequisite verification run unchanged.
T.learner=async(_tx,_ctx,_auth,_anc,_cohortId)=>({proof:{enrollmentRecordId:'enroll_1'}});
C.courseAncestry=async(_tx,_root,_inst,_courseId)=>({course:courseFixture});
const {runUnitBatchProof}=require('../functions/academy_unit_batch_proof_transaction.cjs');
const inst='academy_inst',base=`institutions/${inst}`;
const student={uid:'student_a',token:{institutionId:inst,role:'student',email_verified:true}};
const admin={uid:'admin_a',token:{institutionId:inst,role:'admin',email_verified:true}};
let courseFixture;
class Query{
  constructor(db,path,filters=[],cursor=null,count=Infinity){Object.assign(this,{db,path,filters,cursor,count,isQuery:true});}
  where(field,op,value){return new Query(this.db,this.path,[...this.filters,{field,op,value}],this.cursor,this.count);}
  orderBy(field){if(field!=='__name__')throw Error('test_bad_order');return this;}
  startAfter(cursor){return new Query(this.db,this.path,this.filters,cursor,this.count);}
  limit(count){return new Query(this.db,this.path,this.filters,this.cursor,count);}
}
class DB{
  constructor(size=31){this.docs=new Map();this.abort=false;this.seed(size);}
  doc(path){const db=this;return {path,id:path.split('/').at(-1),collection(name){return db.collection(`${path}/${name}`);}};}
  collection(path){return {doc:id=>this.doc(`${path}/${id}`),
    where:(f,o,v)=>new Query(this,path).where(f,o,v)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  snap(path){const r=this.docs.get(path);return r?{exists:true,data:()=>structuredClone(r)}:{exists:false};}
  query(q){const docs=[...this.docs.entries()].filter(([path,row])=>
    path.startsWith(`${q.path}/`)&&!path.slice(q.path.length+1).includes('/')&&
    q.filters.every(({field,op,value})=>op==='=='&&row[field]===value)&&
    (!q.cursor||path.split('/').at(-1)>q.cursor))
    .sort((a,b)=>a[0].localeCompare(b[0])).slice(0,q.count)
    .map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
    return {docs,size:docs.length};}
  async runTransaction(fn){const pending=[];const tx={get:async(ref)=>ref.isQuery?this.query(ref):this.snap(ref.path),
    create:(ref,row)=>pending.push(['create',ref.path,row]),
    set:(ref,row)=>pending.push(['set',ref.path,row]),
    update:(ref,row)=>pending.push(['update',ref.path,row])};
    const result=await fn(tx);
    if(this.abort)throw Error('abort');
    for(const [kind,path] of pending)if(kind==='create'&&this.docs.has(path))throw Error('duplicate');
    for(const [kind,path,row]of pending)this.put(path,kind==='update'?{...this.docs.get(path),...row}:row);
    return result;
  }
  seed(count){
    courseFixture={recordId:'course_1',institutionId:inst,type:'course',status:'published',
      revision:5,outline:[{id:'unit_1'},{id:'unit_2'}],
      unitAccess:{unit_2:{mode:'open',requiresPrevious:true,previousUnitId:'unit_1'}}};
    for(let i=0;i<count;i++){
      const name=`lesson_${String(i).padStart(4,'0')}`;
      const lesson={recordId:name,institutionId:inst,type:'lesson',parentId:'course_1',
        unitId:'unit_1',status:'published',revision:3};
      this.put(`${base}/academy_catalog/${name}`,lesson);
      const id=H.entryId('lesson','course_1',name,'cohort_1','enroll_1',student.uid);
      const row={recordId:id,kind:'lesson',institutionId:inst,courseId:'course_1',
        lessonId:name,studentUid:student.uid,cohortId:'cohort_1',
        enrollmentRecordId:'enroll_1',lessonRevision:3,courseRevision:5,
        status:'approved',revision:3};
      this.put(`${base}/academy_lesson_completions/${id}`,row);
      this.put(`${base}/academy_lesson_completion_audit/${id}_r3`,{
        recordId:id,revision:3,digest:L.digest(row)});
    }
  }
  root(){return this.doc(base);}
  state(){return this.docs.get(`${base}/academy_unit_proof_states/${M.id('course_1','unit_1',
    'cohort_1','enroll_1',student.uid)}`);}
  async unlocked(proof={enrollmentRecordId:'enroll_1'}){
    return this.runTransaction(tx=>Prereq.unitIsUnlocked(tx,this.root(),courseFixture,
      'unit_2',student.uid,'cohort_1',proof));
  }
}
const at=()=>new Date('2026-11-21T12:00:00Z');
const invoke=(db,action,revision,auth=student)=>runUnitBatchProof({db,auth,now:at,
  serverTimestamp:()=>123,input:{institutionId:inst,courseId:'course_1',
    cohortId:'cohort_1',unitId:'unit_2',action,
    ...(revision===undefined?{}:{expectedRevision:revision})}});
async function approved(db){
  let state=await invoke(db,'start',0);
  while(state.proof.status==='scanning')state=await invoke(db,'advance',state.proof.revision);
  return invoke(db,'finish',state.proof.revision);
}
test('large unit cannot unlock until all prior lesson approvals are scanned',async()=>{
  const db=new DB(33);
  assert.equal(await db.unlocked(),false);
  const result=await approved(db);
  assert.equal(result.proof.status,'approved');
  assert.equal(result.proof.processed,33);
  assert.equal(result.proof.pages,3);
  assert.equal(await db.unlocked(),true);
});
test('a 26-lesson unit uses the 2-page protocol; small units use direct verification',async()=>{
  const big=new DB(26);await approved(big);assert.equal(await big.unlocked(),true);
  const small=new DB(25);assert.equal(await small.unlocked(),true);
  await assert.rejects(invoke(small,'start',0),/unit_proof_batch_not_required/);
});
test('student, cohort and active enrollment cannot be substituted into a saved proof',async()=>{
  const db=new DB(31);await approved(db);
  assert.equal(await db.unlocked({enrollmentRecordId:'enroll_2'}),false);
  await assert.rejects(invoke(db,'status',undefined,admin),/permission_denied/);
  const id=M.id('course_1','unit_1','cohort_1','enroll_1',student.uid);
  assert.ok(db.state().recordId===id);
});
test('revoked learner evidence bumps student epoch and invalidates proof',async()=>{
  const db=new DB(35);await approved(db);assert.equal(await db.unlocked(),true);
  const learnerId=H.entryId('course','course_1',null,'cohort_1','enroll_1',student.uid);
  db.put(`${base}/academy_completion_student_epochs/${learnerId}`,{
    schemaVersion:1,institutionId:inst,courseId:'course_1',recordId:learnerId,revision:1});
  assert.equal(await db.unlocked(),false);
  const result=await invoke(db,'status');assert.equal(result.current,false);
  await assert.rejects(invoke(db,'finish',db.state().revision),/unit_proof_stale_restart_required/);
  // Restart scans only fresh approved evidence.
  const restart=await invoke(db,'start',db.state().revision);
  assert.equal(restart.proof.status,'scanning');
});
test('new published lessons or catalog revisions invalidate prior unit proof',async()=>{
  const db=new DB(32);await approved(db);
  db.put(`${base}/academy_course_catalog_epochs/course_1`,{
    schemaVersion:1,institutionId:inst,courseId:'course_1',recordId:'course_1',revision:1});
  assert.equal(await db.unlocked(),false);
  courseFixture.revision++;
  assert.equal(await db.unlocked(),false);
});
test('stale expected revision and replayed finish are denied',async()=>{
  const db=new DB(40),started=await invoke(db,'start',0);
  await assert.rejects(invoke(db,'advance',0),/revision_conflict/);
  const step=await invoke(db,'advance',started.proof.revision);
  await assert.rejects(invoke(db,'finish',step.proof.revision),/unit_proof_not_ready/);
  while(db.state().status==='scanning')await invoke(db,'advance',db.state().revision);
  const done=await invoke(db,'finish',db.state().revision);
  assert.equal(done.proof.status,'approved');
  await assert.rejects(invoke(db,'finish',done.proof.revision),/unit_proof_not_ready/);
});
test('missing approval, damaged audit or altered persisted proof rejects access',async()=>{
  const db=new DB(31);
  const lessonId='lesson_0003';
  const receiptId=H.entryId('lesson','course_1',lessonId,'cohort_1','enroll_1',student.uid);
  db.docs.get(`${base}/academy_lesson_completions/${receiptId}`).status='revoked';
  await invoke(db,'start',0);
  await assert.rejects(invoke(db,'advance',db.state().revision),/completion_audit_integrity_failed/);
  // Independently audit a real revoked decision: not enough to unlock.
  const entry=db.docs.get(`${base}/academy_lesson_completions/${receiptId}`);
  db.docs.get(`${base}/academy_lesson_completion_audit/${receiptId}_r3`).digest=L.digest(entry);
  await assert.rejects(invoke(db,'advance',db.state().revision),/unit_proof_lessons_not_approved/);
  entry.status='approved';db.docs.get(`${base}/academy_lesson_completion_audit/${receiptId}_r3`).digest=L.digest(entry);
  while(db.state().status==='scanning')await invoke(db,'advance',db.state().revision);
  await invoke(db,'finish',db.state().revision);
  db.state().processed=1200;
  await assert.rejects(db.unlocked(),/unit_proof_audit_failed/);
});
test('transaction rollback leaves no incomplete page receipts',async()=>{
  const db=new DB(31);const first=await invoke(db,'start',0);
  db.abort=true;
  await assert.rejects(invoke(db,'advance',first.proof.revision),/abort/);
  assert.equal(db.state().processed,0);
  assert.equal(db.docs.has(`${base}/academy_unit_proof_audit/${db.state().recordId}_r2`),false);
});
test('unit proof logic bounds pages and rejects malformed persisted sessions',()=>{
  assert.equal(M.PAGE,16);assert.ok(M.MAX_LESSONS>=1000);
  const id=M.id('course_1','unit_1','cohort_1','enroll_1',student.uid);
  assert.match(id,/^up_[a-f0-9]{48}$/);
  assert.throws(()=>M.check({recordId:id},id,inst,'course_1','unit_1',student.uid,
    'cohort_1','enroll_1'),/unit_proof_integrity_failed/);
  assert.throws(()=>M.advance(M.EMPTY,{recordId:'bad!',revision:1}),/unit_proof_digest_invalid/);
});
test('401 previously approved lessons scan safely across 26 bounded pages',async()=>{
  const db=new DB(401),result=await approved(db);
  assert.equal(result.proof.processed,401);
  assert.equal(result.proof.pages,26);
  assert.equal(await db.unlocked(),true);
});
test('batch proof never accepts more than 1200 lessons',async()=>{
  const db=new DB(1201);let result=await invoke(db,'start',0);
  for(let i=0;i<75;i++){
    result=await invoke(db,'advance',result.proof.revision);
  }
  assert.equal(result.proof.processed,1200);
  await assert.rejects(invoke(db,'advance',result.proof.revision),/unit_proof_page_limit/);
  assert.equal(await db.unlocked(),false);
});
test('active or approved scan cannot be needlessly restarted or replayed',async()=>{
  const db=new DB(31);const first=await invoke(db,'start',0);
  await assert.rejects(invoke(db,'start',first.proof.revision),/unit_proof_session_active/);
  await approvedFrom(db);
  await assert.rejects(invoke(db,'start',db.state().revision),/unit_proof_session_active/);
  async function approvedFrom(source){while(source.state().status==='scanning')
    await invoke(source,'advance',source.state().revision);
    await invoke(source,'finish',source.state().revision);}
});

test('ownUnit mode also verifies the final unit for an institutional rate',async()=>{
  const db=new DB(29);
  const input={institutionId:inst,courseId:'course_1',cohortId:'cohort_1',
    unitId:'unit_1',mode:'ownUnit'};
  const call=(action,revision)=>runUnitBatchProof({db,auth:student,now:at,
    serverTimestamp:()=>123,input:{...input,action,
      ...(revision===undefined?{}:{expectedRevision:revision})}});
  let result=await call('start',0);
  while(result.proof.status==='scanning')result=await call('advance',result.proof.revision);
  result=await call('finish',result.proof.revision);
  assert.equal(result.proof.status,'approved');
  assert.equal(result.proof.processed,29);
  const key=require('../functions/academy_unit_cohort_rate_logic.cjs').cohortEpochId('course_1','cohort_1');
  const epoch=db.docs.get(`${base}/academy_completion_student_epochs/${key}`);
  assert.equal(epoch.revision,1);
  assert.equal(await db.unlocked(),true);
});
