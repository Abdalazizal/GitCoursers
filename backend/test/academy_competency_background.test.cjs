'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const W=require('../functions/academy_competency_background.cjs');
const Logic=require('../functions/academy_competency_cohort_logic.cjs');
const Cohort=require('../functions/academy_competency_cohort_transaction.cjs');
const {digest}=require('../functions/academy_training_assignments_logic.cjs');
const inst='academy_inst',actor='administrator_1';
const user={uid:actor,emailVerified:true,disabled:false,
  customClaims:{role:'admin',institutionId:inst}};
const seed=()=>({recordId:Logic.key('course_1','skill_1','cohort_1',actor),
 institutionId:inst,courseId:'course_1',competencyId:'skill_1',cohortId:'cohort_1',
 actorUid:actor,status:'scanning',revision:1,backgroundEnabled:true,backgroundError:'',
 enrollmentEpoch:1,admissionEpoch:1,quizEvidenceEpoch:1,catalogEpoch:1,
 completionEpoch:1,courseRevision:1,cohortRevision:1,termRevision:1,termId:'term_1',
 sourceFingerprint:'a'.repeat(64),cursor:null,processed:0,activeCount:5,
 eligible:0,excludedUnadmitted:0,evidenceComplete:0,mastered:0,blockedPrerequisite:0,
 scoreSum:0,pages:0,expiresAt:Date.now()+500000,completedAtUtc:null});
function fixture(){
 const row=seed(),docs=new Map(),id=row.recordId;
 const collection=(name,owner)=>({
  id:name,parent:owner,doc:key=>({id:key,path:`${owner?.path||''}/${name}/${key}`,
    parent:{id:name,parent:owner,doc:inner=>({id:inner,path:`${owner?.path||''}/${name}/${inner}`})}})});
 const instRef={id:inst,path:`institutions/${inst}`,parent:{id:'institutions'},
   collection:name=>collection(name,instRef)};
 const col=collection('academy_competency_cohort_scans',instRef);
 const ref=col.doc(id);docs.set(ref.path,row);
 const auditPath=`institutions/${inst}/academy_competency_cohort_scan_audit/${id}_r1`;
 docs.set(auditPath,{recordId:id,revision:1,digest:digest(row)});
 const doc={id,ref,data:()=>structuredClone(docs.get(ref.path))};
 const db={
  collectionGroup:()=>({where:(f,op,v)=>{assert.deepEqual([f,op,v],['backgroundEnabled','==',true]);
    return {limit:n=>({get:async()=>({size:Math.min(n,1),docs:[doc]})})};}}),
  runTransaction:async callback=>{
    const changes=[];
    const tx={get:async r=>({exists:docs.has(r.path),data:()=>structuredClone(docs.get(r.path))}),
      set:(r,v)=>changes.push(['set',r.path,v]),create:(r,v)=>changes.push(['create',r.path,v])};
    const value=await callback(tx);
    for(const [type,path,v]of changes){if(type==='create'&&docs.has(path))throw Error('duplicate');docs.set(path,structuredClone(v));}
    return value;
  },docs,ref
 };
 return db;
}
test('background identity requires original active verified admin of same institution',()=>{
 const auth=W.jobIdentity(user,seed());assert.equal(auth.uid,actor);
 for(const changed of [{disabled:true},{emailVerified:false},{customClaims:{role:'teacher',institutionId:inst}},
   {customClaims:{role:'admin',institutionId:'other_inst'}},{uid:'wrong'}])
   assert.throws(()=>W.jobIdentity({...user,...changed},seed()),/revoked/);
});
test('group document must remain bound to institution and deterministic ID',()=>{
 const db=fixture();const row=W.refFromCandidate({id:db.ref.id,ref:db.ref,
   data:()=>db.docs.get(db.ref.path)});
 assert.equal(row.actorUid,actor);
 assert.throws(()=>W.refFromCandidate({id:'fake',ref:db.ref,data:()=>row}),/integrity/);
});
test('revoked account pauses scan with a new immutable audit and no fake progress',async()=>{
 const db=fixture();const r=await W.tick({db,fetchUser:async()=>({...user,disabled:true}),stamp:()=>4321});
 assert.deepEqual([r.selected,r.advanced,r.paused,r.failed],[1,0,1,0]);
 const next=db.docs.get(db.ref.path);
 assert.equal(next.backgroundEnabled,false);assert.equal(next.processed,0);
 assert.equal(next.revision,2);assert.equal(next.backgroundError,'competency_background_identity_revoked');
 const receipt=db.docs.get(`institutions/${inst}/academy_competency_cohort_scan_audit/${next.recordId}_r2`);
 assert.equal(receipt.digest,digest(next));assert.equal(receipt.action,'background_pause');
});
test('audit tampering is fail closed even during scheduler pause',async()=>{
 const db=fixture();db.docs.get(`institutions/${inst}/academy_competency_cohort_scan_audit/${db.ref.id}_r1`).digest='bad';
 const r=await W.tick({db,fetchUser:async()=>({...user,disabled:true})});
 assert.equal(r.failed,1);assert.equal(db.docs.get(db.ref.path).backgroundEnabled,true);
});
test('scheduler enforces strict work budget',async()=>{
 await assert.rejects(W.tick({db:{},maxJobs:6}),/budget/);
 await assert.rejects(W.tick({db:{},stepsPerJob:4}),/budget/);
});
test('authorized background continuation is bounded and keeps actor identity',async()=>{
 const db=fixture(),old=Cohort.run,seen=[];
 Cohort.run=async p=>{seen.push(p);return {report:{revision:p.input.expectedRevision+1,complete:seen.length===2}};};
 try{
  const r=await W.tick({db,fetchUser:async()=>user,stepsPerJob:3});
  assert.equal(r.advanced,2);assert.equal(r.completed,1);
  assert.deepEqual(seen.map(p=>p.auth.uid),[actor,actor]);
  assert.deepEqual(seen.map(p=>p.input.expectedRevision),[1,2]);
 }finally{Cohort.run=old;}
});
test('loss of live department grant during scan pauses instead of publishing stale metrics',async()=>{
 const db=fixture(),old=Cohort.run;
 Cohort.run=async()=>{throw Error('department_permission_denied');};
 try{
  const report=await W.tick({db,fetchUser:async()=>user});
  assert.equal(report.advanced,0);assert.equal(report.paused,1);
  const row=db.docs.get(db.ref.path);
  assert.equal(row.status,'scanning');assert.equal(row.backgroundEnabled,false);
  assert.equal(row.backgroundError,'department_permission_denied');
  assert.equal(row.processed,0);
 }finally{Cohort.run=old;}
});
test('completed or tampered scan is never selected for valid continuation',()=>{
 const db=fixture(),row=db.docs.get(db.ref.path);row.status='completed';
 assert.throws(()=>W.refFromCandidate({id:db.ref.id,ref:db.ref,data:()=>row}),/integrity/);
});
