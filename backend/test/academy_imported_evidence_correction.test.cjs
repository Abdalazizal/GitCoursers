'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {generateKeyPairSync,sign}=require('node:crypto');
const C=require('../functions/academy_imported_evidence_correction_logic.cjs');
const T=require('../functions/academy_imported_evidence_correction_transaction.cjs');
const E=require('../functions/academy_verified_evidence.cjs');
const P=require('../functions/academy_external_provenance_logic.cjs');
const clock='2026-11-19T10:00:00Z',institutionId='school_01';
const teacher={uid:'teacher_1',token:{email_verified:true,role:'teacher',institutionId}};
const admin={uid:'admin_1',token:{email_verified:true,role:'admin',institutionId}};
const alternate={uid:'admin_2',token:{email_verified:true,role:'admin',institutionId}};
const student={uid:'student_1',disabled:false,emailVerified:true,
  customClaims:{institutionId,role:'student'}};
const pair=generateKeyPairSync('ed25519');
const policy={institutionId,sourceSystem:'official_lms',keyId:'key_001',
  authorizationRef:'SHCA-AUTH-2026-000001',disciplineIds:['spec_1'],
  validFrom:'2026-11-01T00:00:00Z',validUntil:'2027-01-01T00:00:00Z',
  publicKeyPem:pair.publicKey.export({format:'pem',type:'spki'}),active:true};
const manifest=[policy],base=`institutions/${institutionId}`;
const originalRecord={kind:'assessment',disciplineId:'spec_1',
  sourceSystem:'official_lms',sourceRecordId:'exam_012',percent:75,result:'passed'};
const documentId=`student_1_${E.evidenceId({institutionId,uid:'student_1',record:originalRecord})}`;
const receiptId=`imp_${'a'.repeat(64)}`;
const original={...originalRecord,studentUid:'student_1',institutionId,
  fieldId:'field_1',auditReceiptId:receiptId};
const statement=({eventId='amend_1',action='correct',
  correction={percent:83,result:'passed'},previousDigest=C.fingerprint(originalRecord),
  sourceSystem=policy.sourceSystem,kind='assessment'}={})=>({
  schemaVersion:1,institutionId,studentUid:'student_1',disciplineId:'spec_1',
  evidenceDocumentId:documentId,sourceSystem,sourceRecordId:'exam_012',kind,
  keyId:policy.keyId,authorizationRef:policy.authorizationRef,eventId,action,
  previousDigest,correction,reason:'Official regrade based on reviewed exam scripts',
  issuedAt:'2026-11-19T09:55:00Z',expiresAt:'2026-11-20T09:55:00Z',
});
function signed(s=statement()){
  return {statement:s,signature:sign(null,Buffer.from(P.canonicalJson(s)),
    pair.privateKey).toString('base64url')};
}
class Ref{
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(name){return new Col(this.db,`${this.path}/${name}`);}
  async get(){return this.db.get(this.path);}
}
class Col{
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Ref(this.db,`${this.path}/${id}`);}
}
class FakeDB{
  constructor(){this.docs=new Map();this.failCommit=false;}
  collection(name){return new Col(this,name);}
  put(path,value){this.docs.set(path,structuredClone(value));}
  get(path){return {exists:this.docs.has(path),
    data:()=>structuredClone(this.docs.get(path))};}
  async runTransaction(action){
    const writes=[],tx={get:ref=>Promise.resolve(this.get(ref.path)),
      set:(ref,value)=>writes.push({ref,value,create:false}),
      create:(ref,value)=>writes.push({ref,value,create:true})};
    const output=await action(tx);
    if(this.failCommit)throw new Error('simulated_firestore_failure');
    for(const w of writes)if(w.create&&this.docs.has(w.ref.path))
      throw new Error('already_exists');
    for(const w of writes)this.put(w.ref.path,w.value);
    return output;
  }
}
function setup(){
  const db=new FakeDB();
  db.put(`${base}/academy_evidence/${documentId}`,original);
  db.put(`official_import_audit/${receiptId}`,{
    status:'committed',sha256:receiptId.slice(4),
    collection:'verified_academy_evidence',institutionId,uid:'student_1',
    recordCount:1,changeTicket:'SHCA-2026-TICKET-0001'});
  db.put(`${base}/academy_catalog/field_1`,{
    institutionId,recordId:'field_1',status:'published',type:'field'});
  db.put(`${base}/academy_catalog/spec_1`,{
    institutionId,recordId:'spec_1',status:'published',type:'discipline',parentId:'field_1'});
  return db;
}
const options=(db,input,auth=teacher,user=student)=>({db,
  input,auth,student:user,manifest,now:()=>clock,
  serverTimestamp:()=>'<server timestamp>'});
const request=(envelope=signed(),expectedRevision=0)=>({
  institutionId,evidenceDocumentId:documentId,envelope,expectedRevision});
const decision=(action,expectedRevision)=>({
  institutionId,evidenceDocumentId:documentId,action,expectedRevision});
async function approved(db){
  await T.propose(options(db,request()));
  return T.decide(options(db,decision('approve',1),admin));
}
function projected(db){
  const p=T.paths(db,institutionId,documentId);
  const row=db.get(p.correction.path).data();
  const s=row.current?.envelope?.statement;
  return C.projectEffectiveImported({original,amendment:row,manifest,now:clock,
    latestAudit:db.get(T.auditRef(p,row.revision).path).data(),
    approvalAudit:row.current?db.get(T.auditRef(p,row.current.revision).path).data():null,
    eventMarker:s?db.get(p.events.doc(P.keyFor(s.sourceSystem,s.keyId,s.eventId)).path).data():null});
}
test('correction policy pins Ed25519 source, discipline, validity and signature',()=>{
  assert.equal(C.readManifest(JSON.stringify(manifest)).length,1);
  assert.equal(C.verifyEnvelope(signed(),manifest,clock).statement.action,'correct');
  assert.throws(()=>C.readManifest(JSON.stringify([policy,policy])),/duplicate/);
  assert.throws(()=>C.verifyEnvelope(signed(),[{...policy,active:false}],clock),
    /source_not_trusted/);
  assert.throws(()=>C.verifyEnvelope(signed(),[{...policy,disciplineIds:['spec_2']}],clock),
    /source_not_trusted/);
  assert.throws(()=>C.verifyEnvelope({...signed(),signature:'x'.repeat(86)},manifest,clock),
    /signature/);
  assert.throws(()=>C.verifyEnvelope(signed(),manifest,'2026-12-02T00:00:00Z'),
    /expired/);
  assert.throws(()=>C.validStatement(statement({correction:{percent:999,result:'passed'}})),
    /statement/);
});
test('teacher proposes signed correction, independent admin approves and original stays immutable',async()=>{
  const db=setup();
  assert.deepEqual(await T.propose(options(db,request())),{
    revision:1,status:'submitted'});
  const p=T.paths(db,institutionId,documentId);
  assert.equal(db.get(p.correction.path).data().pending.record.percent,83);
  assert.equal(db.get(p.original.path).data().percent,75);
  assert.deepEqual(await T.decide(options(db,decision('approve',1),admin)),{
    revision:2,status:'approved'});
  const row=db.get(p.correction.path).data();
  assert.equal(row.current.record.percent,83);
  const audit=db.get(T.auditRef(p,2).path).data();
  assert.equal(C.verifyApproval({original,row,audit,manifest,now:clock}).percent,83);
  assert.equal(projected(db).percent,83);
  assert.equal(db.get(p.original.path).data().percent,75);
  assert.equal([...db.docs.keys()].filter(k=>k.includes('/academy_evidence_amendment_event_keys/')).length,1);
});
test('submission cannot approve itself or be rewritten at stale revision',async()=>{
  const db=setup();await T.propose(options(db,request()));
  await assert.rejects(()=>T.decide(options(db,decision('approve',1),teacher)),
    /permission_denied/);
  await assert.rejects(()=>T.decide(options(db,decision('approve',1),{
    uid:'teacher_1',token:{...teacher.token,role:'admin'}})),/separation_of_duties/);
  await assert.rejects(()=>T.propose(options(db,request())),/under_review/);
  await assert.rejects(()=>T.decide(options(db,decision('approve',0),admin)),
    /revision_conflict/);
  assert.equal(db.get(T.paths(db,institutionId,documentId).correction.path).data().status,
    'submitted');
});
test('signed revocation is approved independently and excludes imported result',async()=>{
  const db=setup();await approved(db);
  const prior=C.fingerprint({kind:'assessment',disciplineId:'spec_1',
    sourceSystem:'official_lms',sourceRecordId:'exam_012',percent:83,result:'passed'});
  const revocation=statement({eventId:'amend_2',action:'revoke',
    correction:null,previousDigest:prior});
  await T.propose(options(db,request(signed(revocation),2)));
  await T.decide(options(db,decision('approve',3),alternate));
  const p=T.paths(db,institutionId,documentId),row=db.get(p.correction.path).data();
  assert.equal(row.status,'revoked');
  assert.equal(C.verifyApproval({original,row,
    audit:db.get(T.auditRef(p,4).path).data(),manifest,now:clock}),null);
  assert.equal(projected(db),null);
  assert.equal(db.get(p.original.path).data().percent,75);
});
test('a revoked imported result can be reinstated only by a new signed and approved event',async()=>{
  const db=setup();await approved(db);
  const prior=C.fingerprint({kind:'assessment',disciplineId:'spec_1',
    sourceSystem:'official_lms',sourceRecordId:'exam_012',percent:83,result:'passed'});
  await T.propose(options(db,request(signed(statement({eventId:'amend_2',
    action:'revoke',correction:null,previousDigest:prior})),2)));
  await T.decide(options(db,decision('approve',3),alternate));
  assert.equal(projected(db),null);
  const restoring=statement({eventId:'amend_3',previousDigest:C.fingerprint(null),
    correction:{percent:91,result:'passed'}});
  await T.propose(options(db,request(signed(restoring),4)));
  assert.equal(projected(db),null);
  await T.decide(options(db,decision('approve',5),admin));
  assert.equal(projected(db).percent,91);
  assert.equal(db.get(T.paths(db,institutionId,documentId).original.path).data().percent,75);
});
test('rejected correction preserves previous approved result and original receipt',async()=>{
  const db=setup();await approved(db);
  const prior=C.fingerprint({kind:'assessment',disciplineId:'spec_1',
    sourceSystem:'official_lms',sourceRecordId:'exam_012',percent:83,result:'passed'});
  await T.propose(options(db,request(signed(statement({eventId:'amend_2',
    previousDigest:prior,correction:{percent:30,result:'failed'}})),2)));
  await T.decide(options(db,decision('reject',3),alternate));
  const p=T.paths(db,institutionId,documentId),row=db.get(p.correction.path).data();
  assert.equal(row.status,'rejected');
  assert.equal(C.verifyApproval({original,row,
    audit:db.get(T.auditRef(p,2).path).data(),manifest,now:clock}).percent,83);
  assert.equal(projected(db).percent,83);
});
test('wrong source, student, receipt, prior digest and unsigned data all fail closed',async()=>{
  for(const mutate of [
    db=>db.docs.get(`${base}/academy_evidence/${documentId}`).auditReceiptId='imp_'+ 'b'.repeat(64),
    db=>db.docs.get(`${base}/academy_evidence/${documentId}`).studentUid='other_user',
    db=>db.docs.get(`${base}/academy_catalog/spec_1`).status='draft',
  ]){
    const db=setup();mutate(db);
    await assert.rejects(()=>T.propose(options(db,request())));
    assert.equal([...db.docs.keys()].filter(x=>x.includes('/academy_evidence_amendments/')).length,0);
  }
  const db=setup();
  await assert.rejects(()=>T.propose(options(db,request(signed(statement({
    previousDigest:'b'.repeat(64)}))))),/prior_digest_conflict/);
  assert.equal(db.docs.has(`${base}/academy_evidence_amendments/${documentId}`),false);
});
test('failed transaction leaves no approval, receipt, or duplicate event marker',async()=>{
  const db=setup();await T.propose(options(db,request()));
  db.failCommit=true;
  await assert.rejects(()=>T.decide(options(db,decision('approve',1),admin)),
    /simulated_firestore_failure/);
  const p=T.paths(db,institutionId,documentId);
  assert.equal(db.get(p.correction.path).data().status,'submitted');
  assert.equal(db.get(T.auditRef(p,2).path).exists,false);
});
test('tampering with approval, source policy or original import invalidates analytics proof',async()=>{
  const db=setup();await approved(db);
  const p=T.paths(db,institutionId,documentId),row=db.get(p.correction.path).data();
  const audit=db.get(T.auditRef(p,2).path).data();
  assert.throws(()=>C.verifyApproval({original,row:{...row,
    current:{...row.current,record:{...row.current.record,percent:100}}},
    audit,manifest,now:clock}),/audit_invalid/);
  assert.throws(()=>C.verifyApproval({original,row,audit,
    manifest:[{...policy,active:false}],now:clock}),/source_not_trusted/);
});
test('analytics ignores pending changes; rejects forged audit, missing event and disabled source',async()=>{
  const db=setup();
  assert.equal(C.projectEffectiveImported({original,amendment:null}).percent,75);
  await T.propose(options(db,request()));
  assert.equal(projected(db).percent,75);
  const p=T.paths(db,institutionId,documentId);
  await T.decide(options(db,decision('approve',1),admin));
  const key=P.keyFor(policy.sourceSystem,policy.keyId,'amend_1');
  const markerPath=p.events.doc(key).path;
  const marker=db.get(markerPath).data();
  db.docs.delete(markerPath);
  assert.throws(()=>projected(db),/event_invalid/);
  db.put(markerPath,marker);
  const approval=db.get(T.auditRef(p,2).path).data();
  db.put(T.auditRef(p,2).path,{...approval,approvedDigest:'f'.repeat(64)});
  assert.throws(()=>projected(db),/audit_invalid/);
  db.put(T.auditRef(p,2).path,approval);
  const latest=db.get(p.correction.path).data();
  db.put(p.correction.path,{...latest,revision:3});
  assert.throws(()=>projected(db),/audit_invalid/);
});
test('audit history validates every revision and detects a modified middle event',async()=>{
  const db=setup();await approved(db);
  const prior=C.fingerprint({kind:'assessment',disciplineId:'spec_1',
    sourceSystem:'official_lms',sourceRecordId:'exam_012',percent:83,result:'passed'});
  await T.propose(options(db,request(signed(statement({eventId:'amend_2',
    previousDigest:prior,correction:{percent:78,result:'passed'}})),2)));
  await T.decide(options(db,decision('reject',3),admin));
  const p=T.paths(db,institutionId,documentId);
  const row=db.get(p.correction.path).data();
  const events=[1,2,3,4].map(i=>db.get(T.auditRef(p,i).path).data());
  assert.equal(C.assertAmendmentChain(row,events).length,4);
  assert.throws(()=>C.assertAmendmentChain(row,
    events.map((e,i)=>i===1?{...e,actorUid:'forged'}:e)),/audit_invalid/);
  assert.throws(()=>C.assertAmendmentChain(row,events.slice(1)),/audit_invalid/);
});
