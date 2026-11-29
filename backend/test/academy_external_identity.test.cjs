'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {generateKeyPairSync}=require('node:crypto');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const P=require('../functions/academy_external_provenance_logic.cjs');
const G=require('../functions/academy_external_source_governance_logic.cjs');
const GT=require('../functions/academy_external_source_governance_transaction.cjs');
const I=require('../functions/academy_external_identity_logic.cjs');
const IT=require('../functions/academy_external_identity_transaction.cjs');
const institutionId='school_01',departmentId='dept_1';
const admin=uid=>({uid,token:{email_verified:true,institutionId,role:'admin'}});
const {publicKey}=generateKeyPairSync('ed25519');
const policy={institutionId,sourceId:'official_sis',keyId:'ed_key_1',
  kind:'enrollment',purpose:'student_enrollment',
  authorizationRef:'SHCA-AUTH-2026-000001',departments:[departmentId],
  validFrom:'2026-11-01T00:00:00Z',validUntil:'2027-01-01T00:00:00Z',
  publicKeyPem:publicKey.export({type:'spki',format:'pem'}),active:true};
const manifest=[policy],now=()=> '2026-11-19T10:00:00Z';
const serverTimestamp=()=> 'SERVER_TIMESTAMP';
function input(action='link',expectedRevision=0,extra={}){
  return {institutionId,departmentId,sourceId:policy.sourceId,keyId:policy.keyId,
    kind:policy.kind,subjectUid:'student_1',externalPersonId:'sis:person_1',
    action,reason:'Cross-checked official identity against the school enrollment file.',
    evidenceReference:'SHCA-IDM-REVIEW-2026-000001',expectedRevision,...extra};
}
function decision(action='approve',revision=1,extra={}){
  const {reason,evidenceReference,...req}=input(action,revision,extra);
  return req;
}
function signedStatement(req=input()){
  return {institutionId:req.institutionId,departmentId:req.departmentId,
    sourceId:req.sourceId,keyId:req.keyId,kind:req.kind,
    record:{subjectUid:req.subjectUid,externalPersonId:req.externalPersonId}};
}
class Ref{
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(name){return new Collection(this.db,`${this.path}/${name}`);}
  async get(){return this.db.snap(this.path);}
}
class Collection{
  constructor(db,path){this.db=db;this.path=path;}
  doc(name){return new Ref(this.db,`${this.path}/${name}`);}
}
class FakeDB{
  constructor(){this.rows=new Map();}
  collection(name){return new Collection(this,name);}
  put(path,data){this.rows.set(path,structuredClone(data));}
  snap(path){const data=this.rows.get(path);return {
    exists:data!==undefined,data:()=>structuredClone(data)};}
  async runTransaction(cb){
    const writes=[];
    const tx={get:async ref=>this.snap(ref.path),
      set:(ref,data)=>writes.push({op:'set',ref,data}),
      create:(ref,data)=>writes.push({op:'create',ref,data}),
      delete:ref=>writes.push({op:'delete',ref})};
    const result=await cb(tx);
    for(const w of writes)if(w.op==='create'&&this.rows.has(w.ref.path))
      throw new Error('already_exists');
    for(const w of writes){
      if(w.op==='delete')this.rows.delete(w.ref.path);
      else this.put(w.ref.path,w.data);
    }
    return result;
  }
}
function setup(){
  const db=new FakeDB();
  db.put(`institutions/${institutionId}/academy_catalog/${departmentId}`,{
    institutionId,recordId:departmentId,status:'published',type:'department'});
  for(const uid of ['admin_1','admin_2','admin_3'])db.put(
    T.paths(db,institutionId,departmentId).access.doc(
      T.accessKey(departmentId,uid)).path,
    {userUid:uid,departmentId,rights:['view','approve'],active:true});
  const request={institutionId,departmentId,sourceId:policy.sourceId,
    keyId:policy.keyId,kind:policy.kind,action:'enable',expectedRevision:0,
    reason:'Official source and authorization independently checked.'};
  const pending=G.planProposal({input:request,auth:admin('admin_1'),
    policy,previous:null});
  const {reason,...d}=request;
  const approved=G.planDecision({input:{...d,action:'approve',expectedRevision:1},
    auth:admin('admin_2'),policy,previous:pending});
  const src=GT.refs(db,institutionId,policy,departmentId);
  const a1=GT.auditEvent('propose',admin('admin_1'),null,pending,policy,now());
  const a2=GT.auditEvent('approve',admin('admin_2'),pending,approved,
    policy,now(),a1.digest);
  db.put(src.doc.path,approved);
  db.put(src.audit.doc(`${src.sourceId}_r1`).path,a1);
  db.put(src.audit.doc(`${src.sourceId}_r2`).path,a2);
  return db;
}
function propose(db,uid,req=input(),m=manifest){return IT.propose({db,auth:admin(uid),
  input:req,manifest:m,now,serverTimestamp});}
function decide(db,uid,req=decision(),m=manifest){return IT.decide({db,
  auth:admin(uid),input:req,manifest:m,now,serverTimestamp});}
function mapping(db,req=input()){const r=IT.refs(db,req);
  return db.snap(r.link.path).exists?db.snap(r.link.path).data():null;}
function auditCount(db){return [...db.rows.keys()]
  .filter(path=>path.includes('/academy_external_identity_audit/')).length;}
test('identity proposal holds a scoped unique external ID but does not grant trust',async()=>{
  const db=setup(),req=input(),r=IT.refs(db,req);
  assert.deepEqual(await propose(db,'admin_1'),
    {revision:1,status:'submitted',active:false});
  assert.equal(db.snap(r.person.path).data().status,'reserved');
  assert.equal(mapping(db).pending.evidenceReference,req.evidenceReference);
  assert.throws(()=>I.assertEffective(mapping(db),signedStatement(),policy),
    /identity_mapping_not_independently_approved/);
  assert.equal(auditCount(db),1);
});
test('second administrator approves mapping and its immutable audit/index',async()=>{
  const db=setup();await propose(db,'admin_1');
  await assert.rejects(()=>decide(db,'admin_1'),/separation_of_duties/);
  assert.deepEqual(await decide(db,'admin_2'),
    {revision:2,status:'approved',active:true});
  const r=IT.refs(db,input());
  assert.equal(db.snap(r.person.path).data().status,'active');
  assert.equal(mapping(db).approvedByUid,'admin_2');
  assert.equal(mapping(db).approvedProposerUid,'admin_1');
  assert.equal(I.assertEffective(mapping(db),signedStatement(),policy),true);
  assert.equal(await IT.assertMapping({get:ref=>ref.get()},db,signedStatement(),policy),true);
  assert.equal(auditCount(db),2);
});
test('uniqueness prevents linking the same source person to two student accounts',async()=>{
  const db=setup();await propose(db,'admin_1');
  await assert.rejects(()=>propose(db,'admin_2',input('link',0,
    {subjectUid:'student_2'})),/identity_mapping_person_collision/);
  await decide(db,'admin_2');
  await assert.rejects(()=>propose(db,'admin_3',input('link',0,
    {subjectUid:'student_2'})),/identity_mapping_person_collision/);
  assert.equal(auditCount(db),2);
});
test('rejected link releases reservation and a fresh independent request can proceed',async()=>{
  const db=setup();await propose(db,'admin_1');
  await decide(db,'admin_2',decision('reject'));
  assert.equal(mapping(db).active,false);
  assert.equal(db.snap(IT.refs(db,input()).person.path).exists,false);
  const changed=input('link',0,{subjectUid:'student_2'});
  await propose(db,'admin_3',changed);
  await decide(db,'admin_1',decision('approve',1,
    {subjectUid:'student_2'}));
  assert.equal(auditCount(db),4);
});
test('unlink requires independent review and releases external ID on approval',async()=>{
  const db=setup();await propose(db,'admin_1');await decide(db,'admin_2');
  await propose(db,'admin_2',input('unlink',2));
  assert.equal(mapping(db).active,true);
  await assert.rejects(()=>decide(db,'admin_2',decision('approve',3)),
    /separation_of_duties/);
  await decide(db,'admin_3',decision('approve',3));
  assert.equal(mapping(db).active,false);
  assert.equal(db.snap(IT.refs(db,input()).person.path).exists,false);
  await assert.rejects(()=>IT.assertMapping({get:r=>r.get()},db,signedStatement(),policy),
    /identity_mapping_not_independently_approved/);
  const replacement=input('link',0,{subjectUid:'student_2'});
  await propose(db,'admin_1',replacement);
  await decide(db,'admin_2',decision('approve',1,{subjectUid:'student_2'}));
  assert.equal(db.snap(IT.refs(db,replacement).person.path).data().subjectUid,'student_2');
});
test('stale revisions and concurrent requests cannot silently replace verified subjects',async()=>{
  const db=setup();await propose(db,'admin_1');
  await assert.rejects(()=>propose(db,'admin_2',input('link',1)),
    /identity_mapping_under_review/);
  await assert.rejects(()=>decide(db,'admin_2',decision('approve',2)),
    /revision_conflict/);
  await decide(db,'admin_2');
  await assert.rejects(()=>propose(db,'admin_3',input('link',2)),
    /identity_mapping_already_active/);
  await assert.rejects(()=>propose(db,'admin_3',input('unlink',1)),
    /revision_conflict/);
  await assert.rejects(()=>propose(db,'admin_3',input('unlink',2,
    {externalPersonId:'sis:other'})),/identity_mapping_immutable/);
});
test('mapping fails when source disabled, audit tampered, or policy rotates',async()=>{
  const db=setup(),src=GT.refs(db,institutionId,policy,departmentId);
  db.put(src.doc.path,{...db.snap(src.doc.path).data(),active:false});
  await assert.rejects(()=>propose(db,'admin_1'),
    /external_source_not_independently_approved/);
  const db2=setup();await propose(db2,'admin_1');
  const r=IT.refs(db2,input());
  db2.put(IT.eventRef(r,1).path,{...db2.snap(IT.eventRef(r,1).path).data(),
    actorUid:'tampered'});
  await assert.rejects(()=>decide(db2,'admin_2'),
    /identity_mapping_audit_integrity_failed/);
  const db3=setup();await propose(db3,'admin_1');
  const changed={...policy,authorizationRef:'SHCA-AUTH-2026-000002'};
  await assert.rejects(()=>decide(db3,'admin_2',decision(),[changed]),
    /external_source_not_independently_approved/);
});
test('audit history verifies linked hash chain and rejects forged state',async()=>{
  const db=setup();await propose(db,'admin_1');await decide(db,'admin_2');
  const result=await IT.history({db,statement:input(),policy});
  assert.equal(result.totalRevisions,2);
  assert.equal(result.history[1].previousDigest,result.history[0].digest);
  assert.equal(result.history[1].evidenceReference,input().evidenceReference);
  const page=await IT.history({db,statement:input(),policy,afterRevision:1});
  assert.equal(page.history.length,1);
  const r=IT.refs(db,input()),current=mapping(db);
  db.put(r.link.path,{...current,evidenceReference:'tampered-reference'});
  await assert.rejects(()=>IT.history({db,statement:input(),policy}),
    /identity_mapping_audit_integrity_failed/);
});
test('invalid identity references and cross-institution roles are rejected',async()=>{
  const db=setup();
  await assert.rejects(()=>propose(db,'admin_1',input('link',0,
    {evidenceReference:'unverified'})),/invalid_identity_mapping_request/);
  await assert.rejects(()=>propose(db,'admin_1',input('link',0,
    {publicKeyPem:'fake'})),/invalid_identity_mapping_request/);
  await assert.rejects(()=>propose(db,'admin_1',input('link',0,
    {departmentId:'other_department'})),/source_department_not_authorized/);
  await assert.rejects(()=>IT.propose({db,auth:{uid:'teacher_1',token:{
    institutionId,role:'teacher',email_verified:true}},input:input(),manifest,now,
    serverTimestamp}),/permission_denied/);
  assert.throws(()=>D.assertIdentity({uid:'student_1',disabled:false,
    emailVerified:true,customClaims:{institutionId:'other_school',role:'student'}},
    'student_1',institutionId,'enrollment'),/unverified_department_identity/);
});
