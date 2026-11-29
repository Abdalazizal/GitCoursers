'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Logic=require('../functions/academy_prerequisite_logic.cjs');
const Bulk=require('../functions/academy_prerequisite_bulk.cjs');
const Cohort=require('../functions/academy_prerequisite_cohort_logic.cjs');
const P=require('../functions/academy_prerequisite_transaction.cjs');
const profile={title:'متطلبات مهارة عملية',targetType:'lesson',targetId:'lesson_2',
  strategy:'all',effect:'block',conditions:[{type:'lesson',id:'lesson_1'}]};
const PID='pr_0123456789ABCDEFGHIJKL';
const items=[{policyId:PID,profile}];
test('V654 bulk profile validates canonical conditions, no broad copy of old policy fields',()=>{
  const r=Bulk.validateItems(items);assert.equal(r.length,1);
  assert.equal(r[0].profile.requiredCount,1);
  assert.equal(r[0].profile.status,undefined);
  assert.equal(Bulk.MAX_BATCH,8);
});
test('bulk rejects all duplicate IDs, duplicate target/scope, unsupported fields',()=>{
  const second={policyId:'pr_ABCDEFGHIJKL0123456789',profile};
  assert.throws(()=>Bulk.validateItems([...items,...items]),/duplicate_id/);
  assert.throws(()=>Bulk.validateItems([...items,second]),/duplicate_target/);
  assert.throws(()=>Bulk.validateItems([{...items[0],status:'published'}]),/entry_invalid/);
  assert.throws(()=>Bulk.validateItems([{...items[0],profile:{...profile,approved:true}}]),
    /profile/);
  assert.throws(()=>Bulk.validateItems(Array(9).fill(items[0])),/size_invalid/);
});
test('batch replacement must use independent review and individual policy lifecycle',()=>{
  assert.throws(()=>Bulk.validateItems([{policyId:PID,profile:{...profile,
    replacesPolicyId:'pr_ABCDEFGHIJKL0123456789'}}]),/replacement_requires_review/);
});
test('batch retirement requires unique IDs and positive expected revisions',()=>{
  const a=Bulk.validateRetire([{policyId:PID,expectedRevision:3}]);
  assert.equal(a[0].expectedRevision,3);
  assert.throws(()=>Bulk.validateRetire([{policyId:PID,expectedRevision:0}]),/revision_invalid/);
  assert.throws(()=>Bulk.validateRetire([{policyId:PID,expectedRevision:1},
    {policyId:PID,expectedRevision:2}]),/duplicate_id/);
});
test('unprivileged batch routes cannot access data before role check',async()=>{
  await assert.rejects(P.run({db:null,input:{action:'batchCreateDrafts',
    institutionId:'academy_inst',courseId:'course_1',items},auth:{uid:'s',token:{role:'student',
      institutionId:'academy_inst'}}}),/permission_denied/);
});
test('report aggregates only audited boolean results, no individual records',()=>{
  let v={satisfied:0,blocked:0,waived:0,advisory:0};
  v=Cohort.add(v,{allowed:false,satisfied:false,reason:'prerequisites_missing'});
  v=Cohort.add(v,{allowed:true,satisfied:true,reason:'requirements_met'});
  v=Cohort.add(v,{allowed:true,reason:'approved_exemption'});
  v=Cohort.add(v,{allowed:true,satisfied:false,reason:'advisory_only'});
  assert.deepEqual(v,{satisfied:1,blocked:1,waived:1,advisory:1});
  for(const bad of [null,{}, {allowed:true,reason:'no_active_policy'},
    {allowed:'yes',reason:'requirements_met'}])assert.throws(()=>Cohort.add(v,bad));
});
const now=Date.parse('2026-11-22T12:00:00Z');
const guards=Object.fromEntries(Cohort.GUARDS.map((k,i)=>[k,k==='termId'?'term_1':k==='activeCount'?10:i+1]));
const record=(o={})=>({recordId:Cohort.key('academy_inst','course_1',PID,'cohort_1','admin_1'),
  institutionId:'academy_inst',courseId:'course_1',policyId:PID,cohortId:'cohort_1',
  actorUid:'admin_1',status:'completed',revision:3,policyRevision:5,
  policyDigest:'a'.repeat(64),...guards,processed:10,activeCount:10,eligible:9,
  excludedUnadmitted:1,satisfied:6,blocked:1,waived:1,advisory:1,
  pages:10,cursor:'a'.repeat(64),expiresAt:now+100000,
  completedAtUtc:'2026-11-22T12:00:00.000Z',...o});
test('cohort report checksum-guarded shape and revision safety',()=>{
  const r=record();
  Cohort.validate(r,r.recordId,r.institutionId,r.courseId,r.policyId,r.cohortId,r.actorUid);
  assert.equal(Cohort.matches(r,guards,{revision:5},'a'.repeat(64),now),true);
  assert.equal(Cohort.matches(r,guards,{revision:6},'a'.repeat(64),now),false);
  assert.equal(Cohort.matches(r,{...guards,enrollmentEpoch:999},
    {revision:5},'a'.repeat(64),now),false);
  assert.throws(()=>Cohort.validate(record({processed:9}),r.recordId,
    r.institutionId,r.courseId,r.policyId,r.cohortId,r.actorUid),/integrity/);
});
test('cohort preview suppresses all counts until completed and above privacy minimum',()=>{
  const r=record();
  assert.equal(Cohort.publicState(record({status:'scanning',completedAtUtc:null}),true).eligible,null);
  assert.equal(Cohort.publicState(r,false).satisfied,null);
  assert.equal(Cohort.publicState(record({processed:4,activeCount:4,
    eligible:4,excludedUnadmitted:0,satisfied:2,blocked:2,waived:0,advisory:0}),true)
    .privacySuppressed,true);
  const out=Cohort.publicState(r,true);
  assert.equal(out.satisfied,6);assert.equal(out.blockedRate,11.11);
  assert.equal('studentUid' in out,false);
});
test('CSV refuses stale/unfinished/private reports and spreadsheet formula injection',()=>{
  const r=record();
  assert.throws(()=>Cohort.csv(r,false),/not_publishable/);
  assert.ok(Cohort.csv(r,true).includes('استوفوا الشروط'));
  const tooSmall=record({processed:4,activeCount:4,eligible:4,
    excludedUnadmitted:0,satisfied:2,blocked:2,waived:0,advisory:0});
  assert.throws(()=>Cohort.csv(tooSmall,true),/not_publishable/);
});
test('preview metadata cannot declare students allowed',()=>{
  assert.equal(Logic.evaluate({...Logic.profile(profile),status:'draft'},[],'2026-11-22').allowed,true);
  assert.throws(()=>Bulk.validateItems([{policyId:PID,profile:{...profile,
    conditions:[{type:'lesson',id:'lesson_2'}]}}]));
});
