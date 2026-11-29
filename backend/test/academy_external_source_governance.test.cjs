'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {generateKeyPairSync}=require('node:crypto');
const P=require('../functions/academy_external_provenance_logic.cjs');
const G=require('../functions/academy_external_source_governance_logic.cjs');
const GT=require('../functions/academy_external_source_governance_transaction.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const institutionId='school_01',departmentId='dept_1';
const admin=uid=>({uid,token:{email_verified:true,role:'admin',institutionId}});
const {publicKey}=generateKeyPairSync('ed25519');
const policy={institutionId,sourceId:'authorized_sis',keyId:'ed25519_01',
  kind:'enrollment',purpose:'student_enrollment',
  authorizationRef:'SHCA-AUTH-2026-100001',departments:[departmentId],
  validFrom:'2026-11-01T00:00:00Z',validUntil:'2027-01-01T00:00:00Z',
  publicKeyPem:publicKey.export({type:'spki',format:'pem'}),active:true};
const manifest=[policy];
function input(action='enable',expectedRevision=0){
  return {institutionId,departmentId,sourceId:policy.sourceId,keyId:policy.keyId,
    kind:policy.kind,action,expectedRevision,
    reason:'The institution has verified its source authorization and purpose.'};
}
class Ref{
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(n){return new Collection(this.db,`${this.path}/${n}`);}
  async get(){return this.db.snap(this.path);}
}
class Collection{
  constructor(db,path){this.db=db;this.path=path;}
  doc(n){return new Ref(this.db,`${this.path}/${n}`);}
}
class FakeDB{
  constructor(){this.rows=new Map();}
  collection(n){return new Collection(this,n);}
  put(path,data){this.rows.set(path,structuredClone(data));}
  snap(path){const data=this.rows.get(path);
    return {exists:data!==undefined,data:()=>structuredClone(data)};}
  async runTransaction(cb){
    const writes=[];
    const tx={get:async ref=>this.snap(ref.path),
      set:(ref,data)=>writes.push({ref,data,create:false}),
      create:(ref,data)=>writes.push({ref,data,create:true})};
    const result=await cb(tx);
    for(const w of writes)if(w.create&&this.rows.has(w.ref.path))
      throw new Error('already_exists');
    for(const w of writes)this.put(w.ref.path,w.data);
    return result;
  }
}
function setup(){
  const db=new FakeDB();
  db.put(`institutions/${institutionId}/academy_catalog/${departmentId}`,
    {institutionId,recordId:departmentId,type:'department',status:'published'});
  for(const uid of ['admin_1','admin_2','admin_3'])
    db.put(T.paths(db,institutionId,departmentId).access.doc(
      T.accessKey(departmentId,uid)).path,
      {userUid:uid,departmentId,rights:['view','approve'],active:true});
  return db;
}
const timestamp=()=> 'SERVER_TIMESTAMP',now=()=> '2026-11-19T10:00:00Z';
function propose(db,uid,req=input(),policies=manifest){
  return GT.propose({db,auth:admin(uid),input:req,manifest:policies,
    serverTimestamp:timestamp,now});
}
function decide(db,uid,action='approve',revision=1,policies=manifest){
  const req=input(action,revision);delete req.reason;
  return GT.decide({db,auth:admin(uid),input:req,manifest:policies,
    serverTimestamp:timestamp,now});
}
function state(db){const r=GT.refs(db,institutionId,policy,departmentId);
  return db.snap(r.doc.path).exists?db.snap(r.doc.path).data():null;}
function events(db){return [...db.rows.keys()]
  .filter(path=>path.includes('/academy_external_source_audit/'));}
test('external policy alone cannot establish institutionally approved SIS trust',()=>{
  assert.throws(()=>G.assertApprovedSource(null,policy),
    /external_source_not_independently_approved/);
  assert.equal(G.publicSummary(null,policy,departmentId).active,false);
  assert.equal(P.policyDigest(policy),P.policyDigest(P.trustFor(manifest,
    institutionId,policy.sourceId,policy.keyId,policy.kind,departmentId)));
});
test('a different administrator approves pinned SIS key, preserving revisions and audit',async()=>{
  const db=setup();
  assert.deepEqual(await propose(db,'admin_1'),
    {revision:1,status:'submitted',active:false});
  assert.equal(G.publicSummary(state(db),policy,departmentId).active,false);
  assert.equal(state(db).pending.policyDigest,P.policyDigest(policy));
  assert.deepEqual(await decide(db,'admin_2'),
    {revision:2,status:'approved',active:true});
  assert.equal(G.assertApprovedSource(state(db),policy),true);
  assert.equal(state(db).approvedByUid,'admin_2');
  assert.equal(state(db).approvedProposerUid,'admin_1');
  assert.equal(events(db).length,2);
  assert.equal(db.snap(GT.refs(db,institutionId,policy,departmentId)
    .audit.doc(`${GT.refs(db,institutionId,policy,departmentId).sourceId}_r2`).path)
    .data().action,'approve');
});
test('self-approval and stale revisions fail closed',async()=>{
  const db=setup();await propose(db,'admin_1');
  await assert.rejects(()=>decide(db,'admin_1'),/separation_of_duties/);
  await assert.rejects(()=>decide(db,'admin_2','approve',2),
    /invalid_source_governance_decision/);
  await assert.rejects(()=>propose(db,'admin_3',input('enable',1)),
    /source_under_review/);
  await decide(db,'admin_2');
  await assert.rejects(()=>propose(db,'admin_1',input('enable',2)),
    /source_already_enabled/);
  await assert.rejects(()=>propose(db,'admin_1',input('disable',1)),
    /revision_conflict/);
  assert.equal(events(db).length,2);
});
test('a rejected proposal has no activation effect and may be resubmitted',async()=>{
  const db=setup();await propose(db,'admin_1');
  assert.deepEqual(await decide(db,'admin_2','reject'),
    {revision:2,status:'rejected',active:false});
  assert.equal(state(db).approvedPolicyDigest,null);
  assert.equal(state(db).pending,null);
  await propose(db,'admin_3',input('enable',2));
  await decide(db,'admin_1','approve',3);
  assert.equal(G.assertApprovedSource(state(db),policy),true);
  assert.equal(events(db).length,4);
});
test('a separately approved disable removes external reliance without deleting records',async()=>{
  const db=setup();await propose(db,'admin_1');await decide(db,'admin_2');
  await propose(db,'admin_2',input('disable',2));
  assert.equal(G.assertApprovedSource(state(db),policy),true);
  await assert.rejects(()=>decide(db,'admin_2','approve',3),/separation_of_duties/);
  await decide(db,'admin_3','approve',3);
  assert.equal(state(db).active,false);
  assert.throws(()=>G.assertApprovedSource(state(db),policy),
    /external_source_not_independently_approved/);
  assert.equal(events(db).length,4);
  await propose(db,'admin_1',input('enable',4));
  await decide(db,'admin_2','approve',5);
  assert.equal(G.assertApprovedSource(state(db),policy),true);
});
test('policy change during review needs a new independent approval of exact digest',async()=>{
  const db=setup();await propose(db,'admin_1');
  const changed=[{...policy,authorizationRef:'SHCA-AUTH-2026-100002'}];
  await assert.rejects(()=>decide(db,'admin_2','approve',1,changed),
    /source_policy_changed_during_review/);
  await decide(db,'admin_2');
  assert.throws(()=>G.assertApprovedSource(state(db),changed[0]),
    /external_source_not_independently_approved/);
  await propose(db,'admin_1',input('enable',2),changed);
  await decide(db,'admin_3','approve',3,changed);
  assert.equal(G.assertApprovedSource(state(db),changed[0]),true);
});
test('source cannot be activated outside pinned department, by ungranted user or with arbitrary key',async()=>{
  const db=setup();
  await assert.rejects(()=>propose(db,'admin_1',{
    ...input(),departmentId:'other_dept'}),/source_department_not_authorized/);
  await assert.rejects(()=>propose(db,'ungranted'),/department_permission_denied/);
  await assert.rejects(()=>propose(db,'admin_1',{...input(),keyId:'fake_key'}),
    /source_trust_not_provisioned/);
  assert.equal(events(db).length,0);
});
test('governance refuses extra fields and insufficient reasons',async()=>{
  const db=setup();
  await assert.rejects(()=>propose(db,'admin_1',{...input(),publicKeyPem:'fake'}),
    /invalid_source_governance_request/);
  await assert.rejects(()=>propose(db,'admin_1',{...input(),reason:'yes'}),
    /invalid_source_governance_request/);
  await assert.rejects(()=>propose(db,'admin_1',{...input(),expectedRevision:-1}),
    /invalid_source_governance_request/);
  assert.equal(events(db).length,0);
});
test('missing or altered source governance audit prevents the next decision',async()=>{
  const db=setup();await propose(db,'admin_1');
  const src=GT.refs(db,institutionId,policy,departmentId);
  const auditPath=src.audit.doc(`${src.sourceId}_r1`).path;
  const event=db.snap(auditPath).data();
  db.put(auditPath,{...event,newStatus:'forged'});
  await assert.rejects(()=>decide(db,'admin_2'),
    /source_governance_audit_integrity_failed/);
  db.rows.delete(auditPath);
  await assert.rejects(()=>decide(db,'admin_2'),
    /source_governance_audit_integrity_failed/);
  assert.equal(state(db).revision,1);
});
test('source audit history verifies chain, review actors, reasons and final state',async()=>{
  const db=setup();await propose(db,'admin_1');await decide(db,'admin_2');
  const result=await GT.history({db,institutionId,departmentId,policy});
  assert.equal(result.integrity,'verified_page');
  assert.equal(result.totalRevisions,2);
  assert.equal(result.nextRevision,null);
  assert.equal(result.history.length,2);
  assert.equal(result.history[1].previousDigest,result.history[0].digest);
  assert.equal(result.history[0].reason,input().reason);
  assert.equal(result.history[1].actorUid,'admin_2');
  const secondPage=await GT.history({db,institutionId,departmentId,
    policy,afterRevision:1});
  assert.equal(secondPage.history.length,1);
  assert.equal(secondPage.history[0].revision,2);
});
test('audit history exposes broken hash links and altered state rather than trusting displayed metadata',async()=>{
  const db=setup();await propose(db,'admin_1');await decide(db,'admin_2');
  const src=GT.refs(db,institutionId,policy,departmentId);
  const approval=db.snap(src.doc.path).data();
  db.put(src.doc.path,{...approval,approvedByUid:'forged'});
  await assert.rejects(()=>GT.history({db,institutionId,departmentId,policy}),
    /source_governance_audit_integrity_failed/);
  db.put(src.doc.path,approval);
  const lastPath=src.audit.doc(`${src.sourceId}_r2`).path;
  const event=db.snap(lastPath).data();
  const broken={...event,previousDigest:'0'.repeat(64)};
  db.put(lastPath,{...broken,digest:P.hash(P.canonicalJson((()=>{
    const {digest,...payload}=broken;return payload;
  })()))});
  await assert.rejects(()=>GT.history({db,institutionId,departmentId,policy}),
    /source_governance_audit_integrity_failed/);
});
