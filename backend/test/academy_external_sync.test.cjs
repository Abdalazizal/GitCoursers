'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {generateKeyPairSync,sign}=require('node:crypto');
const P=require('../functions/academy_external_provenance_logic.cjs');
const G=require('../functions/academy_external_source_governance_logic.cjs');
const GT=require('../functions/academy_external_source_governance_transaction.cjs');
const I=require('../functions/academy_external_identity_logic.cjs');
const IT=require('../functions/academy_external_identity_transaction.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const E=require('../functions/academy_external_provenance_transaction.cjs');
const L=require('../functions/academy_external_sync_logic.cjs');
const S=require('../functions/academy_external_sync_transaction.cjs');
const now='2026-11-19T10:00:00Z',institutionId='school_01',departmentId='dept_1';
const {publicKey,privateKey}=generateKeyPairSync('ed25519');
const policy={institutionId,sourceId:'official_sis',keyId:'ed_key_1',
  kind:'enrollment',purpose:'student_enrollment',
  authorizationRef:'SHCA-AUTH-2026-000001',departments:[departmentId],
  validFrom:'2026-11-01T00:00:00Z',validUntil:'2027-01-01T00:00:00Z',
  publicKeyPem:publicKey.export({type:'spki',format:'pem'}),active:true};
const manifest=[policy];
const config={integrationId:'school_sis',institutionId,departmentId,
  sourceId:'official_sis',keyId:'ed_key_1',kind:'enrollment',
  authorizationRef:policy.authorizationRef,serviceUid:'sync_admin',
  endpoint:'https://sis.academy.example.org/api/v1/attestations',enabled:true};
const credentials=JSON.stringify({school_sis:'0123456789abcdef0123456789abcdef'});
const principal={uid:'sync_admin',disabled:false,emailVerified:true,
  customClaims:{role:'admin',institutionId}};
const service={uid:principal.uid,
  token:{email_verified:true,role:'admin',institutionId}};
function statement({eventId='event_1',sequence=1,sourceId=policy.sourceId}={}){
  return {schemaVersion:1,institutionId,departmentId,sourceId,
    keyId:policy.keyId,kind:'enrollment',eventId,sequence,
    issuedAt:'2026-11-19T09:55:00Z',expiresAt:'2026-11-20T09:55:00Z',
    record:{recordId:'enroll_1',subjectUid:'student_1',
      sourceRecordId:'sis:enroll_2026_1',externalPersonId:'person:2026:01',
      status:'active',cohortId:'cohort_1',enrolledOn:'2026-09-02',
      sourceReference:'admission-2026-student_1'}};
}
function signed(s=statement()){
  return {statement:s,signature:sign(null,Buffer.from(P.canonicalJson(s)),
    privateKey).toString('base64url')};
}
function page(events=[],cursor='next_1'){
  return {schemaVersion:1,events,nextCursor:cursor};
}
function fetcher(result,capture=[]){return async(url,options)=>{
  capture.push({url,options});
  return new Response(JSON.stringify(result),{status:200,
    headers:{'content-type':'application/json; charset=utf-8'}});
};}
class Ref{
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(name){return new Col(this.db,`${this.path}/${name}`);}
  async get(){return this.db.snap(this.path);}
}
class Col{
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Ref(this.db,`${this.path}/${id}`);}
  where(field,operator,value){assert.equal(operator,'==');return new Query(this.db,this.path,field,value);}
}
class Query{
  constructor(db,path,field,value,max=Infinity){Object.assign(this,{db,path,field,value,max});}
  limit(max){return new Query(this.db,this.path,this.field,this.value,max);}
}
class FakeDB{
  constructor(){this.rows=new Map();}
  collection(name){return new Col(this,name);}
  put(path,data){this.rows.set(path,structuredClone(data));}
  snap(path){const value=this.rows.get(path);return {exists:value!==undefined,
    data:()=>structuredClone(value)};}
  query(q){const docs=[...this.rows.entries()].filter(([path,row])=>
    path.startsWith(`${q.path}/`)&&!path.slice(q.path.length+1).includes('/')&&
    row[q.field]===q.value).slice(0,q.max).map(([path])=>({
    id:path.split('/').at(-1),data:()=>this.snap(path).data()}));
    return {size:docs.length,docs};}
  async runTransaction(cb){
    const changes=[];
    const tx={get:async x=>x instanceof Query?this.query(x):this.snap(x.path),
      set:(ref,data)=>changes.push({ref,data,create:false}),
      create:(ref,data)=>changes.push({ref,data,create:true})};
    const result=await cb(tx);
    for(const w of changes)if(w.create&&this.rows.has(w.ref.path))
      throw new Error('already_exists');
    for(const w of changes)this.put(w.ref.path,w.data);
    return result;
  }
}
function setup(){
  const db=new FakeDB();
  db.put(`institutions/${institutionId}/academy_catalog/${departmentId}`,
    {type:'department',recordId:departmentId,institutionId,status:'published'});
  db.put(T.paths(db,institutionId,departmentId).access.doc(
    T.accessKey(departmentId,service.uid)).path,
    {userUid:service.uid,departmentId,rights:['view','approve'],active:true});
  const sourceInput={institutionId,departmentId,sourceId:policy.sourceId,
    keyId:policy.keyId,kind:policy.kind,action:'enable',
    expectedRevision:0,reason:'Independently reviewed source authorization record.'};
  const manager={...service,uid:'admin_1'},reviewer={...service,uid:'admin_2'};
  const proposed=G.planProposal({input:sourceInput,auth:manager,
    policy,previous:null});
  const {reason,...review}=sourceInput;
  const approved=G.planDecision({input:{...review,action:'approve',expectedRevision:1},
    auth:reviewer,policy,previous:proposed});
  const src=GT.refs(db,institutionId,policy,departmentId);
  const a1=GT.auditEvent('propose',manager,null,proposed,policy,now);
  const a2=GT.auditEvent('approve',reviewer,proposed,approved,policy,now,a1.digest);
  db.put(src.doc.path,approved);
  db.put(src.audit.doc(`${src.sourceId}_r1`).path,a1);
  db.put(src.audit.doc(`${src.sourceId}_r2`).path,a2);
  const idInput={institutionId,departmentId,sourceId:policy.sourceId,
    keyId:policy.keyId,kind:policy.kind,subjectUid:'student_1',
    externalPersonId:'person:2026:01',action:'link',expectedRevision:0,
    reason:'Verified identity through independent institutional documents.',
    evidenceReference:'SHCA-ID-2026-01234'};
  const pending=I.planProposal({input:idInput,auth:manager,policy,previous:null});
  const {reason:discard,evidenceReference:discard2,...reviewInput}=idInput;
  const linked=I.planDecision({input:{...reviewInput,action:'approve',expectedRevision:1},
    auth:reviewer,policy,previous:pending});
  const r=IT.refs(db,idInput);
  const l1=IT.auditEvent('propose',manager,null,pending,policy,now);
  const l2=IT.auditEvent('approve',reviewer,pending,linked,policy,now,l1.digest);
  db.put(r.link.path,linked);db.put(r.person.path,IT.indexData(idInput,r,'active'));
  db.put(IT.eventRef(r,1).path,l1);db.put(IT.eventRef(r,2).path,l2);
  db.put(`institutions/${institutionId}/academy_department_records/enroll_1`,
    {institutionId,departmentId,recordId:'enroll_1',type:'enrollment',
      workflowStatus:'approved',current:{active:true,studentUid:'student_1',
        cohortId:'cohort_1',enrolledOn:'2026-09-02',
        sourceReference:'admission-2026-student_1',approvedRevision:3,
        approvedBy:'admin_2'}});
  return db;
}
const options=(db,fetchImpl)=>({db,config,manifest,credentials,
  userLookup:async()=>principal,fetchImpl,now:()=>now,
  serverTimestamp:()=> 'SERVER_TIMESTAMP'});

test('config rejects unsafe endpoints, unknown keys and duplicate source scopes',()=>{
  assert.deepEqual(L.readConfig(''),[]);
  assert.equal(L.readConfig(JSON.stringify([config])).length,1);
  assert.throws(()=>L.readConfig(JSON.stringify([config,{...config,integrationId:'duplicate'}])),
    /duplicate_sync_configuration/);
  for(const endpoint of ['http://sis.academy.example.org/feed',
    'https://localhost/feed','https://127.0.0.1/feed',
    'https://admin:secret@sis.academy.example.org/feed',
    'https://sis.academy.example.org:8443/feed',
    'https://sis.academy.example.org/feed?token=secret']){
    assert.throws(()=>L.validateConfig({...config,endpoint}),/invalid_sync_endpoint/);
  }
  assert.throws(()=>L.validateConfig({...config,unapproved:true}),
    /invalid_sync_configuration/);
});
test('credentials and service identities never enter public status',()=>{
  assert.equal(L.readCredentials(credentials,config).length,32);
  assert.throws(()=>L.readCredentials(JSON.stringify({school_sis:'secret\nhello'}),config),
    /sync_credentials_missing/);
  assert.throws(()=>L.assertServiceUser({...principal,disabled:true},config),
    /sync_service_principal_invalid/);
  const status=L.publicStatus(config,{status:'success',cursor:'opaque_secret_cursor',
    lastApplied:2,receiptRevision:3});
  assert.equal(status.cursorConfigured,true);
  assert.doesNotMatch(JSON.stringify(status),/opaque_secret_cursor|endpoint|token|serviceUid/);
});
test('HTTPS pull forbids redirects, giant bodies and invalid response types',async()=>{
  await assert.rejects(()=>L.fetchPage({config,token:'a'.repeat(24),
    cursor:null,fetchImpl:async()=>new Response('',{status:302})}),
    /sync_remote_status/);
  await assert.rejects(()=>L.fetchPage({config,token:'a'.repeat(24),
    cursor:null,fetchImpl:async()=>new Response('x'.repeat(L.MAX_BYTES+1),
      {headers:{'content-type':'application/json'}})}),/sync_response_too_large/);
  await assert.rejects(()=>L.fetchPage({config,token:'a'.repeat(24),
    cursor:null,fetchImpl:async()=>new Response('{}',
      {headers:{'content-type':'text/html'}})}),/sync_response_type_invalid/);
});
test('the whole remote page must be signed, fresh and scope-matched',()=>{
  assert.equal(L.validatePage(page([signed()]),config,null,manifest,now).events.length,1);
  assert.throws(()=>L.validatePage(page([signed(),signed()]),config,null,manifest,now),
    /duplicate_sync_event/);
  const malformed={...signed(),statement:{...statement(),eventId:'changed'}};
  assert.throws(()=>L.validatePage(page([malformed]),config,null,manifest,now),
    /invalid_external_signature/);
  assert.throws(()=>L.validatePage(page([signed()]),{...config,departmentId:'dept_2'},
    null,manifest,now),/sync_feed_scope_mismatch/);
  assert.throws(()=>L.validatePage(page([signed()],'old'),config,'old',manifest,now),
    /invalid_sync_page/);
});
test('successful sync commits attestation, checkpoint, sanitized audit and replay',async()=>{
  const db=setup(),observed=[];
  const first=await S.syncOnce(options(db,fetcher(page([signed()],'cur_1'),observed)));
  assert.deepEqual({...first},{status:'success',receiptRevision:1,applied:1,replayed:0});
  assert.equal(observed.length,1);
  assert.equal(observed[0].options.redirect,'manual');
  assert.match(observed[0].options.headers.Authorization,/^Bearer /);
  const stateRef=S.refs(db,config).state;
  assert.equal(db.snap(stateRef.path).data().cursor,'cur_1');
  const saved=db.snap(S.receiptRef(S.refs(db,config),1).path).data();
  assert.equal(S.verifyReceipt(db.snap(stateRef.path).data(),saved,config),true);
  assert.doesNotMatch(JSON.stringify(saved),/person:2026|Bearer|sis\.academy/);
  const second=await S.syncOnce(options(db,fetcher(page([signed()],'cur_2'),observed)));
  assert.equal(second.applied,0);assert.equal(second.replayed,1);
  assert.match(observed[1].url,/cursor=cur_1/);
  assert.equal(db.snap(stateRef.path).data().cursor,'cur_2');
});
test('crash after multi-event write allows historical signed replay without lost cursor',async()=>{
  const db=setup();
  const a=signed(statement({eventId:'event_1',sequence:1}));
  const b=signed(statement({eventId:'event_2',sequence:2}));
  const first=await S.syncOnce(options(db,fetcher(page([a,b],'multi_1'))));
  assert.equal(first.applied,2);
  // Models a crash after durable records but before a page checkpoint, followed
  // by the same remote page being returned. The old event is a safe replay.
  const result=await S.syncOnce(options(db,fetcher(page([a,b],'multi_2'))));
  assert.equal(result.applied,0);
  assert.equal(result.replayed,2);
  assert.equal(db.snap(S.refs(db,config).state.path).data().cursor,'multi_2');
  const conflict=signed(statement({eventId:'event_1',sequence:1,
    sourceId:'another_source'}));
  await assert.rejects(()=>S.syncOnce(options(db,fetcher(page([conflict],'bad_multi')))),
    /source_trust_not_provisioned|source_department_not_authorized/);
});
test('invalid batch rejects before ingest and persists only a safe failure receipt',async()=>{
  const db=setup();let fetchCalls=0;
  const bad={...signed(),signature:'x'.repeat(86)};
  await assert.rejects(()=>S.syncOnce(options(db,async()=>{
    fetchCalls++;
    return new Response(JSON.stringify(page([signed(),bad],'next_bad')),
      {headers:{'content-type':'application/json'}});
  })),/invalid_external_signature/);
  const state=db.snap(S.refs(db,config).state.path).data();
  assert.equal(fetchCalls,1);
  assert.equal(state.cursor,null);assert.equal(state.status,'error');
  assert.equal(state.lastErrorCode,'invalid_external_signature');
  assert.equal([...db.rows.keys()].filter(k=>k.includes('/academy_external_events/')).length,0);
  const retried=await S.syncOnce(options(db,fetcher(page([signed()],'retry_1'))));
  assert.equal(retried.status,'success');assert.equal(retried.receiptRevision,2);
});
test('partial provider sequence failure keeps checkpoint and replays first accepted event',async()=>{
  const db=setup();
  const a=signed(statement({eventId:'event_1',sequence:1}));
  const invalidOrder=signed(statement({eventId:'event_2',sequence:3}));
  await assert.rejects(()=>S.syncOnce(options(db,fetcher(page([a,invalidOrder],'bad_seq')))),
    /source_sequence_conflict/);
  const failed=db.snap(S.refs(db,config).state.path).data();
  assert.equal(failed.status,'error');
  assert.equal(failed.cursor,null);
  assert.equal(failed.lastApplied,1);
  const corrected=signed(statement({eventId:'event_2',sequence:2}));
  const recovery=await S.syncOnce(options(db,fetcher(page([a,corrected],'fixed_seq'))));
  assert.equal(recovery.applied,1);
  assert.equal(recovery.replayed,1);
  assert.equal(db.snap(S.refs(db,config).state.path).data().cursor,'fixed_seq');
});
test('historical replay rejects tampered archived statement after a later signed correction',async()=>{
  const db=setup();
  const a=signed(statement({eventId:'event_1',sequence:1}));
  const b=signed(statement({eventId:'event_2',sequence:2}));
  await S.syncOnce(options(db,fetcher(page([a,b],'audit_1'))));
  const stored=E.paths(db,institutionId).events.doc(E.eventKey(a.statement));
  const changed=db.snap(stored.path).data();
  changed.statement.record.status='revoked';
  db.put(stored.path,changed);
  await assert.rejects(()=>S.syncOnce(options(db,fetcher(page([a,b],'audit_2')))),
    /source_event_replay_conflict/);
  assert.equal(db.snap(S.refs(db,config).state.path).data().cursor,'audit_1');
});
test('disabled source or service, busy lease, and tampered receipt fail closed',async()=>{
  const db=setup();let called=0;
  const never=async()=>{called++;return fetcher(page([signed()]))();};
  await assert.rejects(()=>S.syncOnce({...options(db,never),
    userLookup:async()=>({...principal,emailVerified:false})}),
    /sync_service_principal_invalid/);
  assert.equal(called,0);
  const source=GT.refs(db,institutionId,policy,departmentId);
  const original=db.snap(source.doc.path).data();
  db.put(source.doc.path,{...original,active:false});
  await assert.rejects(()=>S.syncOnce(options(db,never)),
    /external_source_not_independently_approved/);
  assert.equal(called,0);
  db.put(source.doc.path,original);
  const busy=S.refs(db,config);
  db.put(busy.state.path,{schemaVersion:1,institutionId,departmentId,
    sourceId:config.sourceId,keyId:config.keyId,kind:config.kind,
    integrationId:config.integrationId,receiptRevision:0,cursor:null,
    leaseOwner:'other',leaseUntilMs:Date.parse(now)+1000000});
  assert.equal((await S.syncOnce(options(db,never))).status,'busy');
  assert.equal(called,0);
  db.put(busy.state.path,{...db.snap(busy.state.path).data(),leaseUntilMs:0});
  assert.equal((await S.syncOnce(options(db,fetcher(page([],'no_changes'))))).status,'success');
  const previous=db.snap(busy.state.path).data();
  db.put(busy.state.path,{...previous,cursor:'forged_cursor'});
  await assert.rejects(()=>S.syncOnce(options(db,never)),/sync_receipt_integrity_failed/);
  assert.equal(called,0);
});
test('multi-source polling isolates failed integration and leaves other source results',async()=>{
  const db=setup(),configs=[{...config,integrationId:'bad_feed',
    endpoint:'https://another.sis.example.org/attestations'},config];
  const results=await S.syncAll({...options(db,fetcher(page([],'next_feed'))),
    configs,credentials,manifest,userLookup:async()=>principal});
  assert.equal(results.length,2);
  assert.equal(results[0].status,'error');
  assert.equal(results[0].errorCode,'sync_credentials_missing');
  assert.equal(results[1].status,'success');
});
