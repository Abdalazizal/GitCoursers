'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const E=require('../functions/academy_competency_evidence_logic.cjs');
const R=require('../functions/academy_competency_evidence_retention.cjs');
const T=require('../functions/academy_competency_evidence_transaction.cjs');
const fs=require('node:fs'),path=require('node:path');
const inst='academy_inst',base=`institutions/${inst}`;
const id='ev_0123456789ABCDEFGHIJKL';
const root={institutionId:inst,courseId:'course_1',competencyId:'skill_1',cohortId:'cohort_1'};
const student={uid:'student_a',token:{role:'student',institutionId:inst,email_verified:true}};
const outsider={uid:'student_b',token:{role:'student',institutionId:inst,email_verified:true}};
const row={...root,recordId:id,criterionId:'criterion_1',studentUid:student.uid,
  status:'reserved',revision:1,filename:'report.pdf',mimeType:'application/pdf',
  sizeBytes:110,sha256:'c'.repeat(64),description:'a legitimate descriptive paragraph',
  skillRevision:2,reviewerUid:null,reviewReason:''};
class Query {
  constructor(db,collection){this.db=db;this.collection=collection;this.criteria=[];this.max=30;}
  where(k,op,v){this.criteria.push([k,op,v]);return this;}
  orderBy(){return this;}
  limit(n){this.max=n;return this;}
  async get(){const docs=[...this.db.docs.entries()]
    .filter(([p,v])=>p.split('/').at(-2)===this.collection&&
      this.criteria.every(([k,op,val])=>op==='=='&&v[k]===val))
    .sort((a,b)=>String(a[1].cancelRequestedAtUtc).localeCompare(String(b[1].cancelRequestedAtUtc)))
    .slice(0,this.max).map(([p,v])=>({id:p.split('/').at(-1),ref:this.db.doc(p),data:()=>structuredClone(v)}));
    return {docs,size:docs.length};}
}
class DB {
  constructor(){this.docs=new Map();}
  doc(p){const self=this;const parts=p.split('/');const parentCollection=parts.slice(0,-1).join('/');
    const institutionParent={id:parts[1],parent:{id:'institutions'},
      collection:name=>self.collection(`institutions/${parts[1]}/${name}`)};
    return {path:p,id:parts.at(-1),parent:{id:parts.at(-2),parent:institutionParent},
      collection:name=>self.collection(`${p}/${name}`)};}
  collection(p){return {doc:id=>this.doc(`${p}/${id}`),where:(k,op,v)=>new Query(this,p.split('/').at(-1)).where(k,op,v)};}
  collectionGroup(name){return new Query(this,name);}
  put(p,v){this.docs.set(p,structuredClone(v));}
  async runTransaction(fn){const writes=[],tx={get:async ref=>this.docs.has(ref.path)?
    {exists:true,data:()=>structuredClone(this.docs.get(ref.path))}:{exists:false},
    set:(ref,v)=>writes.push(['set',ref.path,v]),
    create:(ref,v)=>writes.push(['create',ref.path,v])};
    const result=await fn(tx);
    for(const [op,p] of writes)if(op==='create'&&this.docs.has(p))throw Error('duplicate_record');
    for(const [,p,v] of writes)this.put(p,v);
    return result;}
}
function fixture(){const db=new DB();
  db.put(`${base}/academy_competency_evidence/${id}`,{...row,createdAt:1,updatedAt:1});
  db.put(`${base}/academy_competency_evidence_audit/${id}_r1`,
    {recordId:id,revision:1,digest:E.digest(row),actorUid:student.uid});
  const quotaId=E.quotaKey(row.courseId,row.competencyId,row.cohortId,row.criterionId,row.studentUid);
  db.put(`${base}/academy_competency_evidence_quotas/${quotaId}`,
    {recordId:quotaId,courseId:row.courseId,competencyId:row.competencyId,
      cohortId:row.cohortId,criterionId:row.criterionId,studentUid:row.studentUid,
      reservedCount:1});
  let deletions=0, fail=false;
  const storage={bucket:()=>({file:name=>({delete:async options=>{
    assert.equal(name,E.path(row));assert.deepEqual(options,{ignoreNotFound:true});
    deletions++;if(fail)throw Error('storage_unavailable');}})})};
  const now=()=>new Date('2026-11-22T09:00:00Z');const stamp=()=>111;
  const cancel=(auth=student,rev=1)=>T.run({db,storage,auth,serverTimestamp:stamp,now,
    input:{...root,action:'evidenceCancel',evidenceId:id,expectedRevision:rev}});
  const sweep=(at)=>R.sweep({db,storage,stamp,
    now:()=>new Date(at),log:()=>{}});
  const get=()=>db.docs.get(`${base}/academy_competency_evidence/${id}`);
  const quota=()=>db.docs.get(`${base}/academy_competency_evidence_quotas/${quotaId}`);
  return {db,storage,cancel,sweep,get,quota,get deletions(){return deletions;},set fail(v){fail=v;}};
}
test('owner may withdraw only unreviewed/rejected evidence with revision-audited tombstone',async()=>{
  const f=fixture();
  await assert.rejects(f.cancel(outsider),/permission_denied/);
  await assert.rejects(f.cancel(student,2),/revision_conflict/);
  const v=await f.cancel();
  assert.equal(v.item.status,'delete_pending');
  assert.equal(v.item.cancelRequestedAtUtc,'2026-11-22T09:00:00.000Z');
  assert.equal(f.get().revision,2);
  assert.equal(f.quota().reservedCount,1); // no release until actual deletion
  await assert.rejects(f.cancel(student,2),/withdrawal_denied/);
  assert.equal((await f.sweep('2026-11-22T09:14:59Z')).notDue,1);
  assert.equal(f.quota().reservedCount,1);
  const result=await f.sweep('2026-11-22T09:15:01Z');
  assert.equal(result.deleted,1);
  assert.equal(f.deletions,1);
  assert.equal(f.get().status,'cancelled');
  assert.equal(f.get().filename,'[deleted]');
  assert.equal(f.get().description,'');
  assert.equal(f.quota().reservedCount,0);
  assert.equal(f.quota().totalReservations,1);
  assert.equal((await f.sweep('2026-11-22T09:30:00Z')).selected,0);
  assert.equal(f.quota().reservedCount,0);
});
test('storage outage preserves tombstone and quota, worker safely retries exactly once',async()=>{
  const f=fixture();await f.cancel();f.fail=true;
  const bad=await f.sweep('2026-11-22T09:18:00Z');
  assert.equal(bad.failed,1);assert.equal(f.quota().reservedCount,1);
  assert.equal(f.get().status,'delete_pending');
  f.fail=false;
  assert.equal((await f.sweep('2026-11-22T09:19:00Z')).deleted,1);
  assert.equal(f.quota().reservedCount,0);
});
test('immutable evidence audit corruption prevents cancellation and deletion',async()=>{
  const f=fixture();f.get().description='tampered';
  await assert.rejects(f.cancel(),/audit_failed/);
  assert.equal(f.deletions,0);
});
test('submitted and approved evidence cannot be removed without retention governance',async()=>{
  for(const status of ['submitted','approved']){
    const f=fixture(),item=f.get();item.status=status;
    f.db.docs.get(`${base}/academy_competency_evidence_audit/${id}_r1`).digest=E.digest(item);
    await assert.rejects(f.cancel(),/withdrawal_denied/);
  }
});
test('retention worker is bounded, scheduled and backend-only; API and screen connected',()=>{
  const app=path.join(__dirname,'../..');const read=p=>fs.readFileSync(path.join(app,p),'utf8');
  const indexes=JSON.parse(read('firestore.indexes.json')).indexes;
  assert.ok(indexes.some(x=>x.collectionGroup==='academy_competency_evidence'&&
    x.queryScope==='COLLECTION_GROUP'&&x.fields.map(v=>v.fieldPath).join(',')===
    'status,cancelRequestedAtUtc'));
  assert.match(read('backend/functions/index.cjs'),/academy_competency_evidence_cleanup_callable/);
  assert.match(read('backend/functions/academy_competency_evidence_cleanup_callable.cjs'),/every 10 minutes/);
  assert.match(read('lib/features/academy/academy_competency_evidence_screen.dart'),/evidenceCancel/);
  assert.match(read('storage.rules'),/allow get, list, update, delete: if false/);
});
