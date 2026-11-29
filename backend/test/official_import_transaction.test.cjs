'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {parseImport} = require('../functions/verified_records.cjs');
const {approvedImport, commitOfficialImport, equalRecord} =
  require('../functions/official_import_transaction.cjs');
const input = records => JSON.stringify({schemaVersion:1,
  institutionId:'school_01',uid:'student_01',collection:'verified_tasks',records});
const batch = parseImport(input([{id:'task_1',done:true},{id:'task_2',done:false}]));
const owner = {uid:'student_01',disabled:false,emailVerified:true,customClaims:{institutionId:'school_01'}};
const args = {batch,project:'school-prod01',expectedSha256:batch.sha256,
  ticket:'SHCA-SIGNED-001122',owner};
const plan = approvedImport(args);
class FakeDb {
  constructor() {this.docs = new Map();this.abort=false;}
  doc(path) {return {path};}
  collection(path) {return {doc:id=>this.doc(`${path}/${id}`)};}
  async runTransaction(handler) {
    const writes = [];
    const tx = {
      get:async ref => this.docs.has(ref.path)
        ? {exists:true,data:()=>({...this.docs.get(ref.path)})} : {exists:false},
      create:(ref,value) => writes.push({ref,value}),
    };
    const result = await handler(tx);
    if (this.abort) throw new Error('transaction aborted');
    for (const {ref} of writes) {
      if (this.docs.has(ref.path)) throw new Error('already exists');
    }
    for (const {ref,value} of writes) this.docs.set(ref.path,value);
    return result;
  }
}
const stamp = () => 'server timestamp';
test('official import records and audit commit atomically',async()=>{
  const db = new FakeDb();
  const outcome = await commitOfficialImport({db,batch,plan,serverTimestamp:stamp});
  assert.deepEqual(outcome,{alreadyApplied:false,inserted:2,unchanged:0});
  assert.equal(db.docs.size,3);
  const receipt=db.docs.get(`official_import_audit/${plan.receiptId}`);
  assert.equal(receipt.status,'committed');
  assert.equal(receipt.inserted,2);
  assert.equal(receipt.sha256,batch.sha256);
});
test('replaying an approved export is idempotent',async()=>{
  const db = new FakeDb();
  await commitOfficialImport({db,batch,plan,serverTimestamp:stamp});
  const before = [...db.docs.entries()];
  const again = await commitOfficialImport({db,batch,plan,serverTimestamp:stamp});
  assert.equal(again.alreadyApplied,true);
  assert.deepEqual([...db.docs.entries()],before);
});
test('a failed transaction leaves neither records nor audit',async()=>{
  const db = new FakeDb(); db.abort = true;
  await assert.rejects(commitOfficialImport({db,batch,plan,serverTimestamp:stamp}));
  assert.equal(db.docs.size,0);
});
test('conflicting existing verified record blocks the whole import',async()=>{
  const db = new FakeDb();
  db.docs.set(`${plan.path}/task_1`,{done:false,institutionId:batch.institutionId});
  await assert.rejects(commitOfficialImport({db,batch,plan,serverTimestamp:stamp}),
    /differs/);
  assert.equal(db.docs.size,1);
  assert.equal(db.docs.has(`official_import_audit/${plan.receiptId}`),false);
});
test('identical existing record is retained, not overwritten',async()=>{
  const db = new FakeDb();
  db.docs.set(`${plan.path}/task_1`,{done:true,institutionId:batch.institutionId,
    importedAt:'original'});
  const r = await commitOfficialImport({db,batch,plan,serverTimestamp:stamp});
  assert.equal(r.inserted,1);
  assert.equal(r.unchanged,1);
  assert.equal(db.docs.get(`${plan.path}/task_1`).importedAt,'original');
});
test('audit impersonation stops idempotent replay',async()=>{
  const db = new FakeDb();
  db.docs.set(`official_import_audit/${plan.receiptId}`,
    {sha256:batch.sha256,project:'other-project',status:'committed'});
  await assert.rejects(commitOfficialImport({db,batch,plan,serverTimestamp:stamp}));
});
test('malformed or missing evidence is rejected before database access',()=>{
  for(const bad of [
    {expectedSha256:'f'.repeat(64)},
    {ticket:'APPROVED'},
    {owner:{...owner,disabled:true}},
    {owner:{...owner,emailVerified:false}},
    {owner:{...owner,customClaims:{institutionId:'other_school'}}},
    {project:'prod'},
    {owner:{...owner,uid:'different_student'}},
    {batch:{...batch,documents:[{...batch.documents[0],fields:{done:false}},batch.documents[1]]}},
    {batch:{...batch,documents:[batch.documents[0],batch.documents[0]]}},
  ]) assert.throws(()=>approvedImport({...args,...bad}));
});
test('partial record match is not enough for a trusted import',()=>{
  assert.equal(equalRecord({done:true,institutionId:'school_01'},{done:true}),true);
  assert.equal(equalRecord({done:1},{done:true}),false);
  assert.equal(equalRecord({wrong:true},{done:true}),false);
});
test('verified import may not masquerade as an internally approved source',async()=>{
  const forged=parseImport(JSON.stringify({schemaVersion:1,
    institutionId:'school_01',uid:'student_01',collection:'verified_academy_evidence',
    records:[{kind:'assessment',disciplineId:'spec_1',sourceSystem:'academy_internal',
      sourceRecordId:'exam_1',percent:100,result:'passed'}]}));
  assert.throws(()=>approvedImport({...args,batch:forged,
    expectedSha256:forged.sha256}),/cannot be imported/);
  const db=new FakeDb();
  await assert.rejects(commitOfficialImport({db,batch:forged,plan:{
    receiptId:`imp_${forged.sha256}`,path:'users/student_01/verified_academy_evidence',
    project:'school-prod01',ticket:'SHCA-SIGNED-001122'},serverTimestamp:stamp}),
    /cannot be imported/);
});

test('approved plan cannot be applied to another user or mutated records',async()=>{
  const db=new FakeDb();
  await assert.rejects(commitOfficialImport({db,batch:{...batch,uid:'other'},plan,serverTimestamp:stamp}));
  await assert.rejects(commitOfficialImport({db,batch:{...batch,documents:[
    {...batch.documents[0],fields:{done:false}},batch.documents[1]]},plan,serverTimestamp:stamp}));
  assert.equal(db.docs.size,0);
});
test('receipt metadata must match the approved collection and change ticket',async()=>{
  const db=new FakeDb();
  db.docs.set(`official_import_audit/${plan.receiptId}`,{
    sha256:batch.sha256,project:plan.project,status:'committed',
    institutionId:batch.institutionId,uid:batch.uid,
    collection:'verified_assessments',recordCount:batch.documents.length,
    changeTicket:plan.ticket,
  });
  await assert.rejects(commitOfficialImport({db,batch,plan,serverTimestamp:stamp}));
});

const academicBatch=parseImport(JSON.stringify({schemaVersion:1,
  institutionId:'school_01',uid:'student_01',collection:'verified_academy_evidence',
  records:[{kind:'assessment',disciplineId:'spec_1',sourceSystem:'school_sis',
    sourceRecordId:'exam_100',percent:96,result:'passed'},
  {kind:'achievement',disciplineId:'spec_1',sourceSystem:'school_sis',
    sourceRecordId:'ach_100',status:'completed',completedAt:'2026-10-21T11:20:00Z'}]}));
const academicPlan=approvedImport({...args,batch:academicBatch,
  expectedSha256:academicBatch.sha256});
function seedPublished(db,{parentStatus='published',disciplineStatus='published'}={}) {
  db.docs.set('institutions/school_01/academy_catalog/field_1',{
    recordId:'field_1',institutionId:'school_01',type:'field',status:parentStatus});
  db.docs.set('institutions/school_01/academy_catalog/spec_1',{
    recordId:'spec_1',institutionId:'school_01',type:'discipline',
    status:disciplineStatus,parentId:'field_1'});
}
test('trusted academic import atomically indexes source, catalog parent, and receipt',async()=>{
  const db=new FakeDb();seedPublished(db);
  const out=await commitOfficialImport({db,batch:academicBatch,plan:academicPlan,
    serverTimestamp:stamp});
  assert.equal(out.inserted,2);
  for(const item of academicBatch.documents) {
    const source=db.docs.get(`users/student_01/verified_academy_evidence/${item.id}`);
    const index=db.docs.get(`institutions/school_01/academy_evidence/student_01_${item.id}`);
    assert.equal(source.kind,item.fields.kind);
    assert.equal(index.fieldId,'field_1');
    assert.equal(index.studentUid,'student_01');
    assert.equal(index.auditReceiptId,academicPlan.receiptId);
  }
  assert.equal(db.docs.get(`official_import_audit/${academicPlan.receiptId}`).status,'committed');
  assert.equal((await commitOfficialImport({db,batch:academicBatch,plan:academicPlan,
    serverTimestamp:stamp})).alreadyApplied,true);
});
test('draft or orphan catalog refuses entire official evidence transaction',async()=>{
  for(const options of [{parentStatus:'draft'},{disciplineStatus:'submitted'}]){
    const db=new FakeDb();seedPublished(db,options);
    await assert.rejects(commitOfficialImport({db,batch:academicBatch,plan:academicPlan,
      serverTimestamp:stamp}),/published/);
    assert.equal(db.docs.size,2);
  }
});
test('index mismatch and incomplete imported evidence fail closed',async()=>{
  const db=new FakeDb();seedPublished(db);
  db.docs.set(`institutions/school_01/academy_evidence/student_01_${academicBatch.documents[0].id}`,
    {institutionId:'school_01',studentUid:'student_01',fieldId:'field_1',
      ...academicBatch.documents[0].fields});
  await assert.rejects(commitOfficialImport({db,batch:academicBatch,plan:academicPlan,
    serverTimestamp:stamp}),/index/);
  assert.equal(db.docs.has(`official_import_audit/${academicPlan.receiptId}`),false);
});
test('excessively large institutional dual-index import cannot exceed transaction budget',()=>{
  const many=parseImport(JSON.stringify({schemaVersion:1,institutionId:'school_01',
    uid:'student_01',collection:'verified_academy_evidence',records:Array.from({length:201},(_,i)=>({
      kind:'assessment',disciplineId:'spec_1',sourceSystem:'school_sis',
      sourceRecordId:`exam_${i}`,percent:78,result:'passed'}))}));
  assert.throws(()=>approvedImport({...args,batch:many,expectedSha256:many.sha256}),/rejected/);
});
