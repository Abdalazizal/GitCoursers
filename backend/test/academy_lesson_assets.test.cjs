'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const crypto=require('node:crypto');
const {validateRequest,storagePath,verifyUploaded,signature,decision,actor,MAX_BYTES}=
  require('../functions/academy_lesson_assets_logic.cjs');
const {prepareAsset,finalizeAsset,reviewAsset}=
  require('../functions/academy_lesson_assets_transaction.cjs');

const base='institutions/school_01';
const assetId='a_0123456789ABCDEFGHIJKL';
const teacher={uid:'teacher1',token:{email_verified:true,role:'teacher',institutionId:'school_01'}};
const admin={uid:'admin1',token:{email_verified:true,role:'admin',institutionId:'school_01'}};
const other={uid:'outsider',token:{email_verified:true,role:'admin',institutionId:'other'}};
const student={uid:'student1',token:{email_verified:true,role:'student',institutionId:'school_01'}};
const bytes=Buffer.from('%PDF-1.5\nSome sample contents\n%%EOF');
const hash=crypto.createHash('sha256').update(bytes).digest('hex');
const payload={institutionId:'school_01',lessonId:'lesson_01',assetId,
  filename:'مادة تدريبية.pdf',mimeType:'application/pdf',sizeBytes:bytes.length,sha256:hash};
const stamp={serverTimestamp:()=>'<server-timestamp>'};

class FakeDB {
  constructor(){this.docs=new Map();this.auto=0;this.abort=false;}
  doc(path){return {path,get:async()=>this.snapshot(path),
    collection:name=>this.collection(`${path}/${name}`)};}
  snapshot(path){const value=this.docs.get(path);return value?
    {exists:true,data:()=>structuredClone(value)}:{exists:false};}
  collection(path){return {doc:id=>this.doc(`${path}/${id??`auto_${++this.auto}`}`),
    where:(field,op,value)=>({limit:n=>({query:true,path,field,op,value,n})})};}
  seed() {
    const rows=[
      ['field_01','field',null],['discipline_01','discipline','field_01'],
      ['track_01','track','discipline_01'],['program_01','program','track_01'],
      ['course_01','course','program_01'],['lesson_01','lesson','course_01'],
    ];
    for(const [id,type,parentId] of rows)this.docs.set(`${base}/academy_catalog/${id}`,
      {institutionId:'school_01',recordId:id,type,parentId,status:'published',revision:1});
    return this;
  }
  query(q){const values=[...this.docs.entries()].filter(([key,row])=>
    key.startsWith(q.path+'/') && (q.op==='=='&&row[q.field]===q.value))
      .slice(0,q.n).map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
    return {size:values.length,docs:values};
  }
  async runTransaction(callback){
    const writes=[];
    const tx={get:async ref=>ref.query?this.query(ref):this.snapshot(ref.path),
      create:(ref,value)=>writes.push({kind:'create',path:ref.path,value}),
      update:(ref,value)=>writes.push({kind:'update',path:ref.path,value})};
    const result=await callback(tx);
    if(this.abort)throw new Error('simulated_transaction_abort');
    for(const op of writes){
      if(op.kind==='create'&&this.docs.has(op.path))throw Error('duplicate');
      if(op.kind==='update'&&!this.docs.has(op.path))throw Error('missing');
    }
    for(const op of writes)this.docs.set(op.path,op.kind==='update'
      ?{...this.docs.get(op.path),...op.value}:op.value);
    return result;
  }
  row(){return this.docs.get(`${base}/academy_lesson_assets/${assetId}`);}
  audit(){return [...this.docs.entries()].filter(([path])=>path.includes('/academy_asset_audit/'))
    .map(([,row])=>row);}
}
const storage={bucket:()=>({file:()=>({
  getMetadata:async()=>[{size:String(bytes.length),contentType:'application/pdf',
    metadata:{ownerUid:'teacher1',sha256:hash}}],
  download:async()=>[bytes],
})})};
const prepare=(db,auth=teacher,input=payload)=>prepareAsset({db,auth,input,...stamp});
const finalize=(db,auth=teacher,object=storage)=>finalizeAsset({db,auth,
  storage:object,input:{institutionId:payload.institutionId,assetId},...stamp});
const review=(db,action,expectedRevision,auth=admin,reason='')=>
  reviewAsset({db,auth,input:{institutionId:payload.institutionId,assetId,action,
    expectedRevision,reason},...stamp});

test('reservation validates identifiers, size, type, extension, and filename traversal',()=>{
  assert.equal(validateRequest(payload).recordId,assetId);
  for(const bad of [
    {lessonId:'../../secret'}, {assetId:'x'}, {mimeType:'text/html'},
    {filename:'work.exe'}, {filename:'../work.pdf'}, {filename:'hello.png'},
    {sizeBytes:MAX_BYTES+1}, {sizeBytes:5}, {sizeBytes:1.5},
    {sha256:'abcd'}, {institutionId:'x'},
  ])assert.throws(()=>validateRequest({...payload,...bad}),/invalid_asset_payload/);
  assert.equal(storagePath({institutionId:'school_01',lessonId:'lesson_01',recordId:assetId}),
    `${base.replace('institutions/','academy_lesson_assets/')}/lesson_01/${assetId}`);
});
test('PDF is detected from actual bytes, other signatures rejected',()=>{
  assert.equal(signature(bytes),'application/pdf');
  assert.equal(signature(Buffer.from('%PDF-1.5\nno trailer')) ,null);
  assert.equal(signature(Buffer.from('<html>not a pdf</html>')),null);
  assert.equal(signature(Buffer.alloc(MAX_BYTES+1)),null);
});
test('stored bytes and metadata must match SHA-256, actual type, size and owner',()=>{
  const row={...validateRequest(payload),ownerUid:'teacher1'};
  const meta={contentType:'application/pdf',size:String(bytes.length),
    metadata:{ownerUid:'teacher1',sha256:hash}};
  assert.doesNotThrow(()=>verifyUploaded(row,meta,bytes));
  assert.throws(()=>verifyUploaded(row,{...meta,size:'8'},bytes),/asset_integrity_failed/);
  assert.throws(()=>verifyUploaded(row,{...meta,contentType:'image/png'},bytes),/asset_integrity_failed/);
  assert.throws(()=>verifyUploaded(row,{...meta,metadata:{...meta.metadata,ownerUid:'other'}},bytes),
    /asset_integrity_failed/);
  assert.throws(()=>verifyUploaded(row,meta,Buffer.from('%PDF-1.5\nFAKE\n%%EOF')),
    /asset_integrity_failed/);
});
test('institution, verification and teacher/admin roles are server-enforced',()=>{
  assert.equal(actor(teacher,'school_01','edit'),'teacher1');
  assert.throws(()=>actor(other,'school_01','edit'),/wrong_institution/);
  assert.throws(()=>actor(student,'school_01','edit'),/permission_denied/);
  assert.throws(()=>actor(teacher,'school_01','review'),/permission_denied/);
  assert.throws(()=>actor({...admin,token:{...admin.token,email_verified:false}},
    'school_01','review'),/wrong_institution/);
});
test('prepare -> finalize -> independent review publishes auditable asset',async()=>{
  const db=new FakeDB().seed();
  assert.deepEqual(await prepare(db),{assetId,path:
    `academy_lesson_assets/school_01/lesson_01/${assetId}`,revision:1,status:'reserved'});
  assert.equal(db.row().ownerUid,'teacher1');
  await finalize(db);
  assert.equal(db.row().status,'submitted');
  await review(db,'approve',2);
  assert.equal(db.row().status,'published');
  assert.equal(db.row().revision,3);
  assert.deepEqual(db.audit().map(row=>row.action),['prepare','finalize','approve']);
  assert.ok(db.audit().every(row=>row.digest&&row.lessonId==='lesson_01'));
});
test('student and wrong institution cannot reserve, duplicate ID cannot be reserved',async()=>{
  const db=new FakeDB().seed();
  await assert.rejects(prepare(db,student),/permission_denied/);
  await assert.rejects(prepare(db,other),/wrong_institution/);
  await prepare(db);
  await assert.rejects(prepare(db),/asset_already_reserved/);
  assert.equal(db.audit().length,1);
});
test('reservation rejects absent/non-lesson catalog and enforced per-lesson limit',async()=>{
  const db=new FakeDB().seed();
  await assert.rejects(prepare(db,teacher,{...payload,lessonId:'missing'}),/lesson_not_found/);
  await assert.rejects(prepare(db,teacher,{...payload,lessonId:'course_01'}),/lesson_not_found/);
  for(let i=0;i<80;i++)db.docs.set(`${base}/academy_lesson_assets/old_${i}`,
    {lessonId:'lesson_01'});
  await assert.rejects(prepare(db),/lesson_asset_limit/);
});
test('failed Storage integrity does not move reservation state',async()=>{
  const db=new FakeDB().seed();await prepare(db);
  const corrupt={bucket:()=>({file:()=>({getMetadata:async()=>[{
    size:String(bytes.length),contentType:'application/pdf',
    metadata:{ownerUid:'teacher1',sha256:'0'.repeat(64)}}],
    download:async()=>[bytes]})})};
  await assert.rejects(finalize(db,teacher,corrupt),/asset_integrity_failed/);
  assert.equal(db.row().status,'reserved');assert.equal(db.audit().length,1);
});
test('oversized out-of-band object is refused before server downloads bytes',async()=>{
  const db=new FakeDB().seed();await prepare(db);
  let downloaded=false;
  const giant={bucket:()=>({file:()=>({
    getMetadata:async()=>[{size:String(MAX_BYTES+1)}],
    download:async()=>{downloaded=true;return [Buffer.alloc(MAX_BYTES+1)];},
  })})};
  await assert.rejects(finalize(db,teacher,giant),/asset_integrity_failed/);
  assert.equal(downloaded,false);
  assert.equal(db.row().status,'reserved');
});
test('long-lived Firebase download bearer token is scrubbed before submission',async()=>{
  const db=new FakeDB().seed();await prepare(db);
  const custom={ownerUid:'teacher1',sha256:hash,
    firebaseStorageDownloadTokens:'public-guessable-url-token'};
  const object={bucket:()=>({file:()=>({
    getMetadata:async()=>[{size:String(bytes.length),contentType:'application/pdf',
      metadata:{...custom}}],
    download:async()=>[bytes],
    setMetadata:async value=>{
      for(const [key,val] of Object.entries(value.metadata||{})){
        if(val===null)delete custom[key];else custom[key]=val;
      }
    },
  })})};
  await finalize(db,teacher,object);
  assert.equal(custom.firebaseStorageDownloadTokens,undefined);
  assert.equal(db.row().status,'submitted');
});
test('failed bearer-token cleanup blocks reviewable status',async()=>{
  const db=new FakeDB().seed();await prepare(db);
  const object={bucket:()=>({file:()=>({
    getMetadata:async()=>[{size:String(bytes.length),contentType:'application/pdf',
      metadata:{ownerUid:'teacher1',sha256:hash,
        firebaseStorageDownloadTokens:'still-public'}}],
    download:async()=>[bytes],setMetadata:async()=>{},
  })})};
  await assert.rejects(finalize(db,teacher,object),/asset_token_cleanup_failed/);
  assert.equal(db.row().status,'reserved');
});
test('another uploader cannot finalize and same reservation cannot be finalized twice',async()=>{
  const db=new FakeDB().seed();await prepare(db);
  await assert.rejects(finalize(db,admin),/asset_not_reserved_by_actor/);
  await finalize(db);
  await assert.rejects(finalize(db),/asset_not_reserved_by_actor/);
});
test('teacher cannot approve, owner cannot self-approve as admin, optimistic lock enforced',async()=>{
  const db=new FakeDB().seed();await prepare(db);await finalize(db);
  await assert.rejects(review(db,'approve',2,teacher),/permission_denied/);
  await assert.rejects(review(db,'approve',2,{...admin,uid:'teacher1'}),
    /separation_of_duties/);
  await assert.rejects(review(db,'approve',1),/revision_conflict/);
  assert.equal(db.row().status,'submitted');
});
test('approval revalidates lesson state and every ancestor',async()=>{
  const db=new FakeDB().seed();await prepare(db);await finalize(db);
  db.docs.get(`${base}/academy_catalog/lesson_01`).status='draft';
  await assert.rejects(review(db,'approve',2),/lesson_not_published/);
  db.docs.get(`${base}/academy_catalog/lesson_01`).status='published';
  db.docs.get(`${base}/academy_catalog/discipline_01`).status='draft';
  await assert.rejects(review(db,'approve',2),/parent_not_published/);
  assert.equal(db.row().status,'submitted');
});
test('rejection requires reason and is terminal, revocation takes effect after approval',async()=>{
  const db=new FakeDB().seed();await prepare(db);await finalize(db);
  await assert.rejects(review(db,'reject',2,admin,'short'),/asset_reason_required/);
  await review(db,'reject',2,admin,'محتوى بحاجة للتصحيح');
  assert.equal(db.row().status,'rejected');
  await assert.rejects(review(db,'approve',3),/invalid_asset_transition/);
  const db2=new FakeDB().seed();await prepare(db2);await finalize(db2);
  await review(db2,'approve',2);
  await review(db2,'revoke',3,admin,'محتوى لم يعد مناسبًا');
  assert.equal(db2.row().status,'revoked');
  await assert.rejects(review(db2,'revoke',4,admin,'سحب متكرر للمرفق'),
    /invalid_asset_transition/);
});
test('failed Firestore transaction leaves no partial reservation or audit',async()=>{
  const db=new FakeDB().seed();db.abort=true;
  await assert.rejects(prepare(db),/simulated_transaction_abort/);
  assert.equal(db.row(),undefined);assert.equal(db.audit().length,0);
});
