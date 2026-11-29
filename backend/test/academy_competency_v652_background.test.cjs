'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const W=require('../functions/academy_competency_cohort_gaps_background.cjs');
const S=require('../functions/academy_competency_cohort_gaps_logic.cjs');
const T=require('../functions/academy_competency_cohort_gaps_transaction.cjs');
const {digest}=require('../functions/academy_training_assignments_logic.cjs');
const inst='academy_inst',uid='admin_1';
const user={uid,emailVerified:true,disabled:false,
  customClaims:{role:'admin',institutionId:inst}};
function fixture(){
  const id=S.key(inst,'course_1','skill_1','cohort_1',uid),row={
    recordId:id,institutionId:inst,courseId:'course_1',competencyId:'skill_1',
    cohortId:'cohort_1',actorUid:uid,revision:1,status:'scanning',
    backgroundEnabled:true,backgroundError:'',backgroundUpdatedAtUtc:null,
    threshold:70,rubricEpoch:0,competencyRevision:3,skillDigest:'a'.repeat(64),
    courseRevision:7,catalogEpoch:1,completionEpoch:1,enrollmentEpoch:6,
    admissionEpoch:1,activeCount:1,cohortRevision:3,termId:'term_1',termRevision:1,
    cursor:null,processed:0,eligible:0,excludedUnadmitted:0,assessed:0,
    criteria:S.empty([{id:'cr1',title:'المعيار',weight:100}]),pages:0,
    expiresAt:Date.now()+3600000,completedAtUtc:null};
  const data=new Map(),path=`institutions/${inst}/academy_competency_cohort_gap_scans/${id}`;
  const owner={id:inst,path:`institutions/${inst}`,parent:{id:'institutions'},
    collection:name=>({doc:docId=>({id:docId,path:`institutions/${inst}/${name}/${docId}`})})};
  const col={id:'academy_competency_cohort_gap_scans',parent:owner};
  const ref={id,path,parent:col};
  data.set(path,row);
  data.set(`institutions/${inst}/academy_competency_cohort_gap_audit/${id}_r1`,
    {recordId:id,revision:1,digest:digest(row)});
  const doc={id,ref,data:()=>structuredClone(data.get(path))};
  const db={data,ref,
    collectionGroup:()=>({where:(_f,_op,_v)=>({limit:n=>({get:async()=>({size:n?1:0,docs:[doc]})})})}),
    runTransaction:async fn=>{
      const writes=[],tx={get:async r=>({exists:data.has(r.path),data:()=>structuredClone(data.get(r.path))}),
        set:(r,row)=>writes.push(['set',r.path,row]),create:(r,row)=>writes.push(['create',r.path,row])};
      const res=await fn(tx);
      for(const [type,p,v]of writes){if(type==='create'&&data.has(p))throw Error('duplicate');
        data.set(p,structuredClone(v));}
      return res;
    }};
  return {row,db,doc};
}
test('background gap scanner identity must be the original verified administrator',()=>{
  const {row}=fixture();assert.equal(W.identity(user,row).uid,uid);
  for(const change of [{uid:'other'},{disabled:true},{emailVerified:false},
    {customClaims:{role:'teacher',institutionId:inst}},
    {customClaims:{role:'admin',institutionId:'another'}}])
    assert.throws(()=>W.identity({...user,...change},row),/identity_revoked/);
});
test('scanner never processes a mismatched or disabled state',()=>{
  const {doc,db}=fixture();assert.equal(W.candidate(doc).actorUid,uid);
  assert.throws(()=>W.candidate({...doc,id:'false'}),/integrity/);
  db.data.get(doc.ref.path).status='completed';
  assert.throws(()=>W.candidate(doc),/integrity/);
});
test('revoked identity pauses background scan with signed audit, no progress invention',async()=>{
  const {db}=fixture();const summary=await W.tick({db,
    fetchUser:async()=>({...user,disabled:true}),stamp:()=>123});
  assert.deepEqual([summary.selected,summary.advanced,summary.paused,summary.failed],[1,0,1,0]);
  const row=db.data.get(db.ref.path);
  assert.equal(row.revision,2);assert.equal(row.processed,0);
  assert.equal(row.backgroundEnabled,false);
  const audit=db.data.get(`institutions/${inst}/academy_competency_cohort_gap_audit/${row.recordId}_r2`);
  assert.equal(audit.digest,digest(row));
});
test('tampered background receipt is never silently overwritten',async()=>{
  const {db,row}=fixture();db.data.get(`institutions/${inst}/academy_competency_cohort_gap_audit/${row.recordId}_r1`).digest='bad';
  const r=await W.tick({db,fetchUser:async()=>({...user,disabled:true})});
  assert.equal(r.failed,1);assert.equal(db.data.get(db.ref.path).backgroundEnabled,true);
});
test('background budget limited and original actor passed to each bounded step',async()=>{
  await assert.rejects(W.tick({db:{},maxJobs:6}),/budget/);
  await assert.rejects(W.tick({db:{},stepsPerJob:4}),/budget/);
  const {db}=fixture(),original=T.run,seen=[];
  T.run=async p=>{seen.push(p);return {report:{revision:p.input.expectedRevision+1,
    complete:seen.length===2}};};
  try{
    const summary=await W.tick({db,fetchUser:async()=>user});
    assert.equal(summary.advanced,2);assert.equal(summary.completed,1);
    assert.deepEqual(seen.map(x=>x.auth.uid),[uid,uid]);
    assert.deepEqual(seen.map(x=>x.input.expectedRevision),[1,2]);
  }finally{T.run=original;}
});
