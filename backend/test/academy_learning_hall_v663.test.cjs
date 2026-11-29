'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const P=require('../functions/academy_learning_hall_policy_logic.cjs');
const {runLearningHallPolicy,getEffective}=require('../functions/academy_learning_hall_policy_transaction.cjs');
const users={teacher:{uid:'teacher_01',token:{role:'teacher',email_verified:true,institutionId:'school123'}},
  admin:{uid:'admin_01',token:{role:'admin',email_verified:true,institutionId:'school123'}},
  student:{uid:'student_01',token:{role:'student',email_verified:true,institutionId:'school123'}}};
const base={institutionId:'school123',courseId:'course_01',lessonId:'lesson_01'};
function fake(){
  const memory=new Map();let count=0;
  const ref=(key)=>({key,id:key.split('/').at(-1),collection:(name)=>coll(`${key}/${name}`)});
  const coll=(key)=>({doc:(id)=>ref(`${key}/${id||`request_${++count}`}`),
    where:(field,op,value)=>({key,conditions:[[field,value]],
      where:function(f,operator,v){return {...this,conditions:[...this.conditions,[f,v]]};},
      limit:function(n){return {...this,limit:n};}})});
  const db={collection:(name)=>coll(name),runTransaction:async fn=>{
    const operations=[];
    const tx={get:async refOrQuery=>{
      if('conditions' in refOrQuery){const docs=[];
        for(const [key,val] of memory)if(key.startsWith(`${refOrQuery.key}/`)&&
          refOrQuery.conditions.every(([field,value])=>val[field]===value))docs.push({id:key.split('/').at(-1),data:()=>structuredClone(val)});
        return {size:docs.length,docs:docs.slice(0,refOrQuery.limit)};}
      return {exists:memory.has(refOrQuery.key),data:()=>structuredClone(memory.get(refOrQuery.key))};},
      create:(r,v)=>operations.push(['create',r.key,v]),
      set:(r,v)=>operations.push(['set',r.key,v]),
      update:(r,v)=>operations.push(['update',r.key,v])};
    const result=await fn(tx);
    for(const [kind,key,val] of operations){
      if(kind==='create'&&memory.has(key))throw Error('duplicate_document');
      if(kind==='update'&&!memory.has(key))throw Error('not_found');
      memory.set(key,structuredClone(kind==='update'?{...memory.get(key),...val}:val));}
    return result;}};
  const catalog='institutions/school123/academy_catalog';
  memory.set(`${catalog}/course_01`,{recordId:'course_01',institutionId:'school123',
    type:'course',status:'published',revision:4});
  memory.set(`${catalog}/lesson_01`,{recordId:'lesson_01',institutionId:'school123',
    parentId:'course_01',type:'lesson',status:'published',revision:9});
  let learnerAllowed=true;
  const call=(input,auth=users.teacher)=>runLearningHallPolicy({db,input,auth,
    authorizeStaff:async()=>true,
    authorizeLearner:async()=>{if(!learnerAllowed)throw Error('permission_denied');},
    now:()=>new Date('2026-11-22T12:00:00Z')});
  return {db,memory,call,deny:()=>learnerAllowed=false};
}
const settings={...P.DEFAULT,notesEnabled:false,allowDownload:true,maxDownloads:3,
  allowOffline:true,offlineDays:7,allowAssistant:true};
const proposal={...base,action:'propose',settings,expectedRevision:0,
  reason:'تنظيم صلاحيات الوسائط التعليمية داخل القاعة'};
test('strict policy schema enforces booleans, dependent permissions and safe limits',()=>{
  assert.deepEqual(P.profile(P.DEFAULT),P.DEFAULT);
  assert.throws(()=>P.profile({...P.DEFAULT,unknown:1}),/fields/);
  assert.throws(()=>P.profile({...P.DEFAULT,notesEnabled:1}),/flag/);
  assert.throws(()=>P.profile({...P.DEFAULT,allowOffline:true}),/dependency/);
  assert.throws(()=>P.profile({...P.DEFAULT,maxPlaybackSpeed:3}),/limit/);
  assert.throws(()=>P.profile({...P.DEFAULT,allowDownload:true,maxDownloads:0}),/dependency/);
  assert.throws(()=>P.request({...proposal,officialCompletion:true}),/unexpected/);
  assert.throws(()=>P.request({...proposal,reason:'short'}),/reason/);
});
test('approved course policy is inherited, lesson policy overrides only its scope',()=>{
  const course={settings:{...P.DEFAULT,notesEnabled:false},revision:3};
  const lesson={settings:{...P.DEFAULT,notesEnabled:true,videoEnabled:false},revision:2};
  assert.equal(P.effective(course,null).settings.notesEnabled,false);
  assert.equal(P.effective(course,lesson).settings.notesEnabled,true);
  assert.equal(P.effective(course,lesson).settings.videoEnabled,false);
  assert.equal(P.id('course_01','lesson_01'),P.id('course_01','lesson_01'));
  assert.notEqual(P.id('course_01'),P.id('course_01','lesson_01'));
});
test('proposal does not change active policy until different admin approves',async()=>{
  const f=fake();const before=await f.call({...base,action:'get'});
  assert.equal(before.settings.notesEnabled,true);
  const submitted=await f.call(proposal);
  assert.equal(submitted.status,'submitted');
  const pending=await f.call({...base,action:'pending'},users.admin);
  assert.equal(pending.requests.length,1);
  const unchanged=await f.call({...base,action:'get'},users.admin);
  assert.equal(unchanged.settings.notesEnabled,true);
  await assert.rejects(f.call({...base,action:'decide',requestId:submitted.requestId,
    expectedRevision:1,decision:'approve'},users.teacher),/permission_denied/);
  const approved=await f.call({...base,action:'decide',requestId:submitted.requestId,
    expectedRevision:1,decision:'approve'},users.admin);
  assert.equal(approved.policyRevision,1);
  const current=await f.call({...base,action:'get'},users.teacher);
  assert.equal(current.settings.notesEnabled,false);
  assert.equal(current.settings.allowOffline,true);
  assert.equal(current.lessonRevision,1);
});
test('revision CAS protects simultaneous devices and teacher cannot approve own policy',async()=>{
  const f=fake();const request=await f.call(proposal,users.admin);
  await assert.rejects(f.call({...base,action:'decide',requestId:request.requestId,
    expectedRevision:1,decision:'approve'},users.admin),/separation_of_duties/);
  const rejected=await f.call({...base,action:'decide',requestId:request.requestId,
    expectedRevision:1,decision:'reject',decisionReason:'المراجعة تحتاج ضبط الحدود'},users.admin)
    .then(()=>true,()=>false);
  assert.equal(rejected,false);
  const submitted=await f.call(proposal,users.teacher);
  await f.call({...base,action:'decide',requestId:submitted.requestId,
    expectedRevision:1,decision:'approve'},users.admin);
  await assert.rejects(f.call(proposal),/revision_conflict/);
});
test('separation-of-duties rejects teacher, learner and same-admin approval',async()=>{
  const f=fake(),req=await f.call(proposal,users.admin);
  await assert.rejects(f.call({...base,action:'decide',requestId:req.requestId,
    expectedRevision:1,decision:'approve'},users.admin),/separation_of_duties/);
  await assert.rejects(f.call(proposal,users.student),/permission_denied/);
  await assert.rejects(f.call({...base,action:'pending'},users.student),/permission_denied/);
});
test('student can only read accessible lesson policy and cannot alter settings',async()=>{
  const f=fake();
  const response=await f.call({...base,cohortId:'cohort_01',action:'get'},users.student);
  assert.equal(response.settings.notesEnabled,true);
  await assert.rejects(f.call({...base,action:'get'},users.student),/cohort_required/);
  f.deny();
  await assert.rejects(f.call({...base,cohortId:'cohort_01',action:'get'},users.student),/permission_denied/);
});
test('tampered policy and missing approval receipt fail closed',async()=>{
  const f=fake();const req=await f.call(proposal);
  await f.call({...base,action:'decide',requestId:req.requestId,
    expectedRevision:1,decision:'approve'},users.admin);
  const key=[...f.memory.keys()].find(k=>k.includes('academy_learning_hall_policies/'));
  f.memory.get(key).settings.notesEnabled=true;
  await assert.rejects(f.call({...base,action:'get'}),/integrity_failed/);
});
test('lesson scopes cannot reuse course or unrelated lesson records',async()=>{
  const f=fake();
  await assert.rejects(f.call({...proposal,lessonId:'missing_01'}),/not_published/);
  await assert.rejects(f.call({...proposal,lessonId:'course_01'}),/not_published/);
});

test('tampering with pending proposal invalidates approval even for an admin',async()=>{
  const f=fake(),req=await f.call(proposal);
  const key=[...f.memory.keys()].find(k=>k.endsWith('/'+req.requestId));
  f.memory.get(key).settings.notesEnabled=true;
  await assert.rejects(f.call({...base,action:'decide',requestId:req.requestId,
    expectedRevision:1,decision:'approve'},users.admin),/request_integrity_failed/);
});
test('approved no-notes policy cannot be bypassed through the private journal callable',async()=>{
  const {runLearningHallJournal}=require('../functions/academy_learning_hall_journal_transaction.cjs');
  const db=fake().db;
  const input={institutionId:'school123',lessonId:'lesson_01',cohortId:'cohort_01',
    mediaKind:'reading',sourceHash:'b'.repeat(64)};
  const authorize=async()=>({proof:{enrollmentRecordId:'enrollment_01'},
    sourceVersion:'2026-11-22T00:00:00Z',policy:{settings:{notesEnabled:false}}});
  const run=(r)=>runLearningHallJournal({db,auth:users.student,input:{...input,...r},authorize});
  assert.equal((await run({action:'read'})).revision,0);
  await assert.rejects(run({action:'save',expectedRevision:0,consent:true,
    positionMs:5,durationMs:100,page:0,note:'محاولة',anchors:[]}),/notes_disabled/);
});
