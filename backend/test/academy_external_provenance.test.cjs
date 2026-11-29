'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {generateKeyPairSync,sign}=require('node:crypto');
const P=require('../functions/academy_external_provenance_logic.cjs');
const E=require('../functions/academy_external_provenance_transaction.cjs');
const G=require('../functions/academy_external_source_governance_logic.cjs');
const GT=require('../functions/academy_external_source_governance_transaction.cjs');
const I=require('../functions/academy_external_identity_logic.cjs');
const IT=require('../functions/academy_external_identity_transaction.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const inst='school_01',dept='dept_1';
const clock='2026-11-19T10:00:00Z';
const admin={uid:'admin_1',token:{email_verified:true,institutionId:inst,role:'admin'}};
const otherAdmin={uid:'admin_2',token:{email_verified:true,institutionId:inst,role:'admin'}};
const {publicKey,privateKey}=generateKeyPairSync('ed25519');
const policy={institutionId:inst,sourceId:'official_sis',keyId:'ed_key_1',
  kind:'enrollment',purpose:'student_enrollment',
  authorizationRef:'SHCA-AUTH-2026-000001',departments:[dept],
  validFrom:'2026-11-01T00:00:00Z',validUntil:'2027-01-01T00:00:00Z',
  publicKeyPem:publicKey.export({type:'spki',format:'pem'}),active:true};
const hrPolicy={...policy,sourceId:'official_hr',kind:'staff',purpose:'staff_employment'};
const manifest=[policy,hrPolicy];
function statement(overrides={}){
  const {record:recordOverride,...rest}=overrides;
  return {schemaVersion:1,institutionId:inst,departmentId:dept,
    sourceId:'official_sis',keyId:'ed_key_1',kind:'enrollment',
    eventId:'event_001',sequence:1,issuedAt:'2026-11-19T09:55:00Z',
    expiresAt:'2026-11-20T09:55:00Z',
    record:{recordId:'enroll_1',subjectUid:'student_1',
      sourceRecordId:'sis:2026:enrollment_1',externalPersonId:'student:external:1',
      status:'active',cohortId:'cohort_1',enrolledOn:'2026-09-02',
      sourceReference:'admission-2026-student_1',...recordOverride},...rest};
}
function signed(s=statement()){
  return {statement:s,signature:sign(null,Buffer.from(P.canonicalJson(s)),privateKey).toString('base64url')};
}
class Ref {
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(name){return new Col(this.db,`${this.path}/${name}`);}
  async get(){return this.db.snap(this.path);}
}
class Col {
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Ref(this.db,`${this.path}/${id}`);}
  where(field,operator,value){assert.equal(operator,'==');return new Query(this.db,this.path,field,value);}
}
class Query {
  constructor(db,path,field,value,max=Infinity){Object.assign(this,{db,path,field,value,max});}
  limit(max){return new Query(this.db,this.path,this.field,this.value,max);}
  async get(){return this.db.query(this);}
}
class FakeDB {
  constructor(){this.rows=new Map();}
  collection(name){return new Col(this,name);}
  put(path,data){this.rows.set(path,structuredClone(data));}
  snap(path){const row=this.rows.get(path);return {exists:row!==undefined,
    data:()=>structuredClone(row)};}
  query(q){const docs=[...this.rows.entries()].filter(([path,data])=>
    path.startsWith(`${q.path}/`)&&!path.slice(q.path.length+1).includes('/')&&
    data[q.field]===q.value).slice(0,q.max).map(([path])=>({
    id:path.split('/').at(-1),data:()=>this.snap(path).data()}));
    return {size:docs.length,docs};}
  async runTransaction(cb){
    const changes=[];
    const tx={get:async x=>x instanceof Query?this.query(x):this.snap(x.path),
      set:(ref,data)=>changes.push({ref,data,create:false}),
      create:(ref,data)=>changes.push({ref,data,create:true})};
    const value=await cb(tx);
    for(const w of changes)if(w.create&&this.rows.has(w.ref.path))throw new Error('already_exists');
    for(const w of changes)this.put(w.ref.path,w.data);
    return value;
  }
}
function seedMapping(db,s,pinned){
  const input={institutionId:inst,departmentId:dept,sourceId:pinned.sourceId,
    keyId:pinned.keyId,kind:pinned.kind,subjectUid:s.record.subjectUid,
    externalPersonId:s.record.externalPersonId,action:'link',expectedRevision:0,
    reason:'Identity matched against independently reviewed institutional source.',
    evidenceReference:'SHCA-IDM-APPROVED-2026-1'};
  const pending=I.planProposal({input,auth:{...admin,uid:'admin_3'},
    policy:pinned,previous:null});
  const {reason,evidenceReference,...review}=input;
  const approved=I.planDecision({input:{...review,action:'approve',
    expectedRevision:1},auth:otherAdmin,policy:pinned,previous:pending});
  const r=IT.refs(db,input);
  const proposal=IT.auditEvent('propose',{...admin,uid:'admin_3'},
    null,pending,pinned,clock);
  const decision=IT.auditEvent('approve',otherAdmin,pending,approved,
    pinned,clock,proposal.digest);
  db.put(r.link.path,approved);
  db.put(r.person.path,IT.indexData(input,r,'active'));
  db.put(IT.eventRef(r,1).path,proposal);
  db.put(IT.eventRef(r,2).path,decision);
}
function setup(){
  const db=new FakeDB(),base=`institutions/${inst}`;
  db.put(`${base}/academy_catalog/${dept}`,{type:'department',recordId:dept,
    institutionId:inst,status:'published'});
  db.put(T.paths(db,inst,dept).access.doc(T.accessKey(dept,admin.uid)).path,{
    userUid:admin.uid,departmentId:dept,rights:['view','approve'],active:true});
  for(const pinned of manifest){
    const request={institutionId:inst,departmentId:dept,sourceId:pinned.sourceId,
      keyId:pinned.keyId,kind:pinned.kind,action:'enable',expectedRevision:0,
      reason:'Verified authority and independently approved external purpose.'};
    const pending=G.planProposal({input:request,auth:{...admin,uid:'admin_3'},
      policy:pinned,previous:null});
    const {reason,...decisionFields}=request;
    const approved=G.planDecision({input:{...decisionFields,action:'approve',
      expectedRevision:1},auth:otherAdmin,policy:pinned,
      previous:pending});
    const src=GT.refs(db,inst,pinned,dept);
    const proposalEvent=GT.auditEvent('propose',{...admin,uid:'admin_3'},
      null,pending,pinned,clock);
    const decisionEvent=GT.auditEvent('approve',otherAdmin,pending,approved,
      pinned,clock,proposalEvent.digest);
    db.put(src.doc.path,approved);
    db.put(src.audit.doc(`${src.sourceId}_r1`).path,proposalEvent);
    db.put(src.audit.doc(`${src.sourceId}_r2`).path,decisionEvent);
  }
  // Pinned SIS/HR keys are effective only alongside independently reviewed
  // source-approval records and their intact immutable audit events.
  db.put(`${base}/academy_department_records/enroll_1`,{
    institutionId:inst,departmentId:dept,recordId:'enroll_1',
    type:'enrollment',workflowStatus:'approved',current:{active:true,
      studentUid:'student_1',cohortId:'cohort_1',enrolledOn:'2026-09-02',
      sourceReference:'admission-2026-student_1',approvedRevision:3,
      approvedBy:'admin_2'}});
  seedMapping(db,statement(),policy);
  return db;
}
const options=(db,envelope=signed(),m=manifest)=>({db,auth:admin,
  envelope,manifest:m,now:()=>clock,serverTimestamp:()=> 'SERVER_TIMESTAMP'});
test('external policy is pinned, purpose-limited and department-scoped',()=>{
  assert.equal(P.readManifest(JSON.stringify(manifest)).length,2);
  assert.throws(()=>P.readManifest('[]'.repeat(80000)),/source_trust_not_provisioned/);
  assert.throws(()=>P.readManifest(JSON.stringify([...manifest,policy])),/duplicate_source_policy/);
  assert.throws(()=>P.verifyEnvelope(signed(),[{...policy,departments:['dept_2']}],clock),
    /source_department_not_authorized/);
  assert.throws(()=>P.verifyEnvelope(signed(),[{...policy,purpose:'misc'}],clock),
    /untrusted_source_configuration/);
  assert.throws(()=>P.verifyEnvelope(signed(),[],clock),/source_trust_not_provisioned/);
  assert.equal(P.readManifest(JSON.stringify([{...policy,active:false}])).length,1);
  assert.throws(()=>P.verifyEnvelope(signed(),[{...policy,active:false}],clock),
    /source_trust_disabled/);
});
test('Ed25519 signature, exact schema, time, authorization and tampering checked',()=>{
  const verified=P.verifyEnvelope(signed(),manifest,clock);
  assert.equal(verified.purpose,'student_enrollment');
  assert.equal(verified.authorizationRef,policy.authorizationRef);
  assert.match(verified.sha256,/^[a-f0-9]{64}$/);
  assert.throws(()=>P.verifyEnvelope({...signed(),statement:{...statement(),eventId:'changed'}},
    manifest,clock),/invalid_external_signature/);
  assert.throws(()=>P.verifyEnvelope(signed({...statement(),kind:'staff'}),manifest,clock),
    /invalid_signed_record/);
  assert.throws(()=>P.verifyEnvelope(signed({...statement(),unexpected:true}),manifest,clock),
    /invalid_signed_statement/);
  assert.throws(()=>P.verifyEnvelope(signed(statement({expiresAt:'2026-11-19T09:59:59Z'})),
    manifest,clock),/source_attestation_expired_or_out_of_scope/);
  assert.throws(()=>P.verifyEnvelope(signed(statement({issuedAt:'2026-11-19T10:06:00Z'})),
    manifest,clock),/source_attestation_expired_or_out_of_scope/);
});
test('internal approval and signed SIS evidence combine without promoting local study',async()=>{
  const db=setup(),s=signed();
  assert.equal(P.reconcile(db.snap(`institutions/${inst}/academy_department_records/enroll_1`).data(),[])
    .status,'internal_only');
  const committed=await E.commit(options(db,s));
  assert.deepEqual(committed,{alreadyApplied:false,status:'corroborated',sequence:1});
  const count=db.rows.size;
  assert.deepEqual(await E.commit(options(db,s)),
    {alreadyApplied:true,status:'corroborated',sequence:1});
  assert.equal(db.rows.size,count);
  const row=db.snap(`institutions/${inst}/academy_department_records/enroll_1`).data();
  assert.equal(row.current.approvedBy,'admin_2'); // signed event never edits internal approval
  const bindings=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,bindings.get('enroll_1')).status,'corroborated');
  assert.equal(db.rows.size,16); // V6.02 data + immutable identity link and its audit
});
test('signed SIS events require separately approved subject-to-external identity mapping',async()=>{
  const db=setup(),r=IT.refs(db,statement());
  db.rows.delete(r.link.path);
  await assert.rejects(()=>E.commit(options(db)),
    /identity_mapping_not_independently_approved/);
  assert.equal([...db.rows.keys()].filter(k=>k.includes('/academy_external_events/')).length,0);
});
test('identity revocation or tampered approval audit degrades existing SIS provenance',async()=>{
  const db=setup();await E.commit(options(db));
  const r=IT.refs(db,statement());
  const row=db.snap(`institutions/${inst}/academy_department_records/enroll_1`).data();
  const events=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,events.get('enroll_1')).status,'corroborated');
  db.put(r.link.path,{...db.snap(r.link.path).data(),active:false});
  const invalid=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,invalid.get('enroll_1')).status,'integrity_failed');
  await assert.rejects(()=>E.commit(options(db)),
    /identity_mapping_not_independently_approved/);
});
test('without dual-admin approval, signed external events cannot be ingested',async()=>{
  const db=setup();
  const path=`institutions/${inst}/academy_external_source_approvals/${P.sourceApprovalKey({
    institutionId:inst,departmentId:dept,sourceId:policy.sourceId,keyId:policy.keyId,
    kind:policy.kind})}`;
  db.rows.delete(path);
  await assert.rejects(()=>E.commit(options(db)),
    /external_source_not_independently_approved/);
  assert.equal([...db.rows.keys()].filter(k=>k.includes('/academy_external_events/')).length,0);
});
test('disabled or stale approval invalidates already stored signatures without erasing them',async()=>{
  const db=setup();await E.commit(options(db));
  const path=`institutions/${inst}/academy_external_source_approvals/${P.sourceApprovalKey({
    institutionId:inst,departmentId:dept,sourceId:policy.sourceId,keyId:policy.keyId,
    kind:policy.kind})}`;
  const row=db.snap(`institutions/${inst}/academy_department_records/enroll_1`).data();
  db.put(path,{...db.snap(path).data(),active:false});
  const bindings=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,bindings.get('enroll_1')).status,'integrity_failed');
  await assert.rejects(()=>E.commit(options(db)),
    /external_source_not_independently_approved/);
  assert.equal([...db.rows.keys()].filter(k=>k.includes('/academy_external_events/')).length,1);
});
test('tampered source approval audit invalidates new imports and historical correlation',async()=>{
  const db=setup();await E.commit(options(db));
  const src=GT.refs(db,inst,policy,dept);
  const lastAudit=src.audit.doc(`${src.sourceId}_r2`).path;
  db.put(lastAudit,{...db.snap(lastAudit).data(),actorUid:'forged_admin'});
  const row=db.snap(`institutions/${inst}/academy_department_records/enroll_1`).data();
  const bindings=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,bindings.get('enroll_1')).status,'integrity_failed');
  await assert.rejects(()=>E.commit(options(db,signed(statement({
    eventId:'event_002',sequence:2})))),/source_governance_audit_integrity_failed/);
});
test('signed corrections create new immutable events and reveal conflicts',async()=>{
  const db=setup(),s=statement();
  await E.commit(options(db,signed(s)));
  const corrected=statement({eventId:'event_002',sequence:2,
    record:{sourceReference:'admission-corrected-2026'}});
  const result=await E.commit(options(db,signed(corrected)));
  assert.equal(result.status,'conflict');
  assert.equal([...db.rows.keys()].filter(k=>k.includes('/academy_external_events/')).length,2);
  const row=db.snap(`institutions/${inst}/academy_department_records/enroll_1`).data();
  const bindings=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.deepEqual(P.reconcile(row,bindings.get('enroll_1')).sources[0].differences,
    ['sourceReference']);
  const revoked=statement({eventId:'event_003',sequence:3,
    record:{sourceReference:'admission-corrected-2026',status:'revoked'}});
  await E.commit(options(db,signed(revoked)));
  const after=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,after.get('enroll_1')).status,'external_revoked');
  assert.equal(db.snap(`institutions/${inst}/academy_department_records/enroll_1`)
    .data().current.active,true); // internal approval is independent
});
test('source sequence, identity, reuse, replay and departmental permissions fail closed',async()=>{
  const db=setup(),s=statement();
  await assert.rejects(()=>E.commit(options(db,signed(statement({sequence:2})))),
    /source_sequence_conflict/);
  await assert.rejects(()=>E.commit(options(db,signed(statement({record:{status:'revoked'}})))),
    /source_revocation_without_record/);
  const misbound=statement({record:{subjectUid:'other_1',
    externalPersonId:'student:external:other'}});
  seedMapping(db,misbound,policy);
  await assert.rejects(()=>E.commit(options(db,signed(misbound))),
    /signed_subject_identity_mismatch/);
  await assert.rejects(()=>E.commit({...options(db),auth:otherAdmin}),
    /department_permission_denied/);
  await assert.rejects(()=>E.commit({...options(db),auth:{...admin,token:{...admin.token,
    institutionId:'school_02'}}}),/permission_denied/);
  await E.commit(options(db,signed(s)));
  await assert.rejects(()=>E.commit(options(db,signed(statement({eventId:'event_002',sequence:3})))),
    /source_sequence_conflict/);
  await assert.rejects(()=>E.commit(options(db,signed(statement({eventId:'event_001',sequence:2})))),
    /source_event_replay_conflict/);
  db.put(`institutions/${inst}/academy_department_records/enroll_2`,{
    institutionId:inst,departmentId:dept,recordId:'enroll_2',type:'enrollment',
    current:{active:true,studentUid:'student_2',cohortId:'cohort_1',enrolledOn:'2026-09-02',
      sourceReference:'admission-2026-student_2'}});
  const reused=statement({eventId:'event_002',record:{recordId:'enroll_2',
    subjectUid:'student_2',externalPersonId:'student:external:2',
    sourceReference:'admission-2026-student_2'}});
  seedMapping(db,reused,policy);
  await assert.rejects(()=>E.commit(options(db,signed(reused))),
    /external_record_mapped_twice/);
});
test('key loss, event tampering and changed internal claims cannot be verified',async()=>{
  const db=setup(),s=signed();await E.commit(options(db,s));
  const rowPath=`institutions/${inst}/academy_department_records/enroll_1`;
  const row=db.snap(rowPath).data();
  row.current.sourceReference='admission-manual-other';db.put(rowPath,row);
  let bindings=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,bindings.get('enroll_1')).status,'conflict');
  bindings=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest:[],rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,bindings.get('enroll_1')).status,'integrity_failed');
  const path=E.paths(db,inst).events.doc(E.eventKey(s.statement)).path;
  db.put(path,{...db.snap(path).data(),signature:'tampered'});
  bindings=await E.collect({db,institutionId:inst,departmentId:dept,
    manifest,rows:[row],now:()=>clock});
  assert.equal(P.reconcile(row,bindings.get('enroll_1')).status,'integrity_failed');
  await assert.rejects(()=>E.commit(options(db,signed(statement({
    eventId:'event_002',sequence:2})))),/previous_source_integrity_failed/);
});
test('HR staff attestations use the same restricted corroboration channel',async()=>{
  const db=setup();
  db.put(`institutions/${inst}/academy_department_records/staff_1`,{
    institutionId:inst,departmentId:dept,recordId:'staff_1',type:'staff',
    current:{active:true,userUid:'teacher_1',role:'teacher',approvedRevision:3}});
  const s={...statement(),kind:'staff',sourceId:'official_hr',record:{
    recordId:'staff_1',subjectUid:'teacher_1',sourceRecordId:'hr:staff_1',
    externalPersonId:'hr:person_1',status:'active',role:'teacher'}};
  seedMapping(db,s,hrPolicy);
  const result=await E.commit(options(db,signed(s)));
  assert.equal(result.status,'corroborated');
  const staff=db.snap(`institutions/${inst}/academy_department_records/staff_1`).data();
  const bound=await E.collect({db,institutionId:inst,departmentId:dept,manifest,
    rows:[staff],now:()=>clock});
  assert.equal(P.reconcile(staff,bound.get('staff_1')).status,'corroborated');
});
