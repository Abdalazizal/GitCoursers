'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {runExamStudio,saveExam,decideExam} = require('../functions/academy_exam_studio.cjs');
const {runExamDesk} = require('../functions/academy_exam_lifecycle.cjs');
const {readObjectiveKeys} = require('../functions/academy_exam_objective_key.cjs');
const {accessKey} = require('../functions/academy_department_enterprise_transaction.cjs');
const {setup,people,institutionId,departmentId,examId:oldExamId,root} = require('./fixtures/exam_workflow.cjs');
const {teacher,reviewer,coordinator,student} = people;
const examId = 'new_keyed';
const keys = {q1:'four',q2:'false'};
const path = root+'/academy_examinations/'+examId;
const snapshot = rev => root+'/academy_exam_objective_keys/'+examId+'_r'+rev;

function paper() {
  return {institutionId,departmentId,examId,cohortId:'cohort_1',courseId:'track_1',
    title:'Applied mathematics',resourceId:'room_1',proctorUids:[teacher.uid],
    startAt:'2026-11-24T06:00:00Z',endAt:'2026-11-24T07:00:00Z',
    outcomeIds:['addition'],passPoints:4,questions:[
      {id:'q1',kind:'multiple_choice',stem:'Add two to two',points:4,options:['four','five'],outcomeIds:['addition']},
      {id:'q2',kind:'true_false',stem:'Zero is greater than one',points:2,outcomeIds:['addition']},
      {id:'q3',kind:'essay',stem:'Explain your reasoning',points:4,rubric:'Show the calculation',outcomeIds:['addition']},
    ]};
}

const context = (f,auth,input) => ({db:f.db,auth,getUser:f.getUser,now:f.now,serverTimestamp:f.now,
  input:{institutionId,departmentId,examId,expectedActorUid:auth.uid,...input}});
const save = (f,revision,fields={},auth=teacher) =>
  saveExam(context(f,auth,{...paper(),...fields,expectedRevision:revision}));
const decide = (f,auth,action,expectedRevision,more={}) =>
  decideExam(context(f,auth,{action,expectedRevision,...more}));
const get = (f,auth,fields={}) => runExamStudio(context(f,auth,{action:'get',...fields}));
const key = (f,auth,expectedRevision,fields={}) => runExamStudio(context(f,auth,{action:'key',expectedRevision,...fields}));
const verifiedKeys = (f,exam) => f.db.runTransaction(tx =>
  readObjectiveKeys(tx,f.db.collection('institutions').doc(institutionId),exam));

function setRights(f,auth,rights) {
  const grant = root+'/academy_department_access/'+accessKey(departmentId,auth.uid);
  f.db.put(grant,{...f.db.rows.get(grant),rights});
}

test('only a salted commitment is filed on the signed paper; private key survives independent publication and is never sent to students',async()=>{
  const f = await setup();
  await decide(f,reviewer,'cancel',3,{examId:oldExamId,reason:'Replacement paper.'});
  const original = paper();
  await save(f,0,{answerKeys:keys,startAt:'2026-11-17T06:00:00Z',endAt:'2026-11-17T07:00:00Z',
    questions:original.questions.map(q=>({...q,correctAnswer:'client-only-injection'}))});
  const first = (await get(f,teacher)).exam;
  const privateDraft = structuredClone(f.db.rows.get(snapshot(1)));
  assert.deepEqual(Object.keys(first.objectiveKey).sort(),['digest','enabled','revision']);
  assert.equal(first.objectiveKey.enabled,true);
  assert.equal(first.objectiveKey.revision,1);
  assert.match(first.objectiveKey.digest,/^[a-f0-9]{64}$/);
  assert.match(privateDraft.salt,/^[a-f0-9]{64}$/);
  assert.deepEqual(privateDraft.answerKeys,keys);
  assert.deepEqual(await key(f,teacher,1),{examId,revision:1,answerKeys:keys});
  assert.doesNotMatch(JSON.stringify(first),/answerKeys|correctAnswer|client-only-injection|"false"/);
  assert.ok(!JSON.stringify(first).includes(privateDraft.salt));
  await decide(f,teacher,'submit',1);
  assert.deepEqual((await get(f,reviewer)).exam.objectiveKey,first.objectiveKey);
  await decide(f,reviewer,'approve',2);
  assert.deepEqual(f.db.rows.get(path).objectiveKey,first.objectiveKey);
  assert.deepEqual(f.db.rows.get(snapshot(1)),privateDraft);
  assert.equal(f.byCollection('academy_exam_objective_keys').length,1);
  assert.deepEqual(await verifiedKeys(f,f.db.rows.get(path)),keys);
  for (const event of f.byCollection('academy_examination_audit')) {
    assert.doesNotMatch(JSON.stringify(event),/answerKeys|correctAnswer|"false"/);
    assert.ok(!JSON.stringify(event).includes(privateDraft.salt));
  }
  const desk = action => runExamDesk({...context(f,student,{}),input:{institutionId,examId,action}});
  await desk('start');
  const sitting = await desk('view');
  assert.equal(sitting.exam.questions.length,3);
  assert.doesNotMatch(JSON.stringify(sitting),/objectiveKey|answerKeys|correctAnswer|client-only-injection|"false"/);
});

test('every objective answer must be present, exact and valid; essay answers and prototype properties cannot fill missing entries',async()=>{
  const f = await setup();
  const prior = structuredClone(f.db.rows);
  const invalid = [
    null,[],true,{q1:'four'}, {q1:'four',q2:false}, {q1:' four ',q2:'false'},
    {q1:'not an option',q2:'false'},{q1:'four',q2:'False'}, {...keys,q3:'private'},
    {q1:'four',q3:'false'}, Object.assign(Object.create({q2:'false'}),{q1:'four'}),
  ];
  for (const answerKeys of invalid)
    await assert.rejects(save(f,0,{answerKeys}),/invalid_exam_answer_keys|incomplete_exam_answer_keys/);
  assert.deepEqual(f.db.rows,prior);
  const questions = paper().questions.map((q,i)=>({...q,id:['constructor','updatedAt','toString'][i]}));
  await assert.rejects(save(f,0,{questions,answerKeys:{updatedAt:'true',extra:'four'}}),/incomplete_exam_answer_keys/);
  const specialKeys = {constructor:'five',updatedAt:'true'};
  await save(f,0,{questions,answerKeys:specialKeys});
  assert.deepEqual((await key(f,teacher,1)).answerKeys,specialKeys);
  const row = f.db.rows.get(snapshot(1));
  f.db.put(snapshot(1),{...row,answerKeys:{...specialKeys,updatedAt:'false'}});
  await assert.rejects(key(f,teacher,1),/exam_key_integrity_failed/);
});

test('an earlier client can retain unchanged objective semantics; edits to scoring content require an explicit key or manual reset',async()=>{
  const f = await setup();
  await save(f,0,{answerKeys:keys});
  const older = structuredClone(f.db.rows.get(snapshot(1)));
  const original = paper().questions;
  const displayChange = [original[1],{...original[2],rubric:'Explain each step'},original[0]];
  await save(f,1,{title:'Revised title',questions:displayChange,
    objectiveKey:{enabled:false,revision:99,digest:'ignored'}});
  const current = (await get(f,teacher)).exam;
  assert.equal(current.objectiveKey.revision,2);
  assert.equal(current.objectiveKey.enabled,true);
  assert.notEqual(f.db.rows.get(snapshot(2)).salt,older.salt);
  assert.deepEqual(f.db.rows.get(snapshot(1)),older);
  assert.deepEqual((await key(f,teacher,2)).answerKeys,keys);
  for (const update of [{stem:'Subtract two from four'},{options:['five','four']},{points:3},{outcomeIds:[]}]) {
    const questions = [{...original[0],...update},...original.slice(1)];
    await assert.rejects(save(f,2,{questions}),/exam_answer_keys_must_be_confirmed/);
    assert.equal(f.db.rows.has(snapshot(3)),false);
  }
  const changed = [{...original[0],stem:'Add two to three'},...original.slice(1)];
  await save(f,2,{questions:changed,answerKeys:{...keys,q1:'five'}});
  assert.equal((await key(f,teacher,3)).answerKeys.q1,'five');
  await save(f,3,{answerKeys:{}});
  assert.deepEqual((await key(f,teacher,4)).answerKeys,{});
  assert.equal(f.db.rows.get(path).objectiveKey.enabled,false);
  await save(f,4,{questions:changed,objectiveKey:current.objectiveKey});
  assert.deepEqual((await key(f,teacher,5)).answerKeys,{});
  assert.equal(f.db.rows.get(path).objectiveKey.revision,5);
  assert.deepEqual(f.db.rows.get(snapshot(1)),older);
  await assert.rejects(save(f,4,{answerKeys:keys}),/revision_conflict/);
  assert.equal(f.db.rows.has(snapshot(6)),false);
});

test('key access enforces campus, department, current authentication, revision and the independent reviewer role',async()=>{
  const f = await setup();
  await save(f,0,{answerKeys:keys},coordinator);
  await save(f,1);
  setRights(f,reviewer,['view','approve']);
  setRights(f,coordinator,['view','approve']);
  setRights(f,people.rechecker,['view']);
  assert.equal((await get(f,people.rechecker)).exam.objectiveKey.enabled,true);
  await assert.rejects(key(f,student,2),/permission_denied/);
  await assert.rejects(key(f,teacher,2,{expectedActorUid:reviewer.uid}),/permission_denied/);
  await assert.rejects(key(f,teacher,2,{institutionId:'other_tenant'}),/permission_denied/);
  await assert.rejects(key(f,teacher,2,{departmentId:'foreign_department'}),/permission_denied|department_not_published/);
  await assert.rejects(key(f,teacher,1),/revision_conflict/);
  await assert.rejects(key(f,teacher,'2'),/revision_conflict/);
  await assert.rejects(key(f,reviewer,2),/permission_denied/);
  await decide(f,teacher,'submit',2);
  await assert.rejects(key(f,coordinator,3),/permission_denied/);
  await assert.rejects(key(f,people.rechecker,3),/permission_denied/);
  assert.deepEqual((await key(f,reviewer,3)).answerKeys,keys);
  f.identities.get(reviewer.uid).disabled = true;
  await assert.rejects(key(f,reviewer,3),/permission_denied/);
  f.identities.get(reviewer.uid).disabled = false;
  await decide(f,reviewer,'approve',3);
  await assert.rejects(key(f,reviewer,4),/permission_denied/);
  setRights(f,teacher,['view']);
  await assert.rejects(key(f,teacher,4),/permission_denied/);
});

test('missing, swapped and altered snapshots block scoring, submission and approval atomically',async()=>{
  const f = await setup();
  await save(f,0,{answerKeys:keys});
  const row = structuredClone(f.db.rows.get(snapshot(1)));
  for (const bad of [null,{...row,examId:oldExamId},{...row,revision:9},{...row,departmentId:'other'},
    {...row,paperDigest:'0'.repeat(64)},{...row,answerKeys:{...keys,q2:'true'}},{...row,salt:'1'.repeat(64)}]) {
    if (bad) f.db.put(snapshot(1),bad); else f.db.rows.delete(snapshot(1));
    const before = structuredClone(f.db.rows);
    await assert.rejects(verifiedKeys(f,f.db.rows.get(path)),/exam_key_integrity_failed/);
    await assert.rejects(decide(f,teacher,'submit',1),/exam_key_integrity_failed/);
    await assert.rejects(save(f,1,{answerKeys:{}}),/exam_key_integrity_failed/);
    assert.deepEqual(f.db.rows,before);
  }
  f.db.put(snapshot(1),row);
  await decide(f,teacher,'submit',1);
  f.db.put(snapshot(1),{...row,answerKeys:{}});
  const before = structuredClone(f.db.rows);
  await assert.rejects(decide(f,reviewer,'approve',2),/exam_key_integrity_failed/);
  assert.deepEqual(f.db.rows,before);
});

test('immutable snapshot collisions fail without changing the paper or audit',async()=>{
  const f = await setup();
  await save(f,0,{answerKeys:keys});
  f.db.put(snapshot(2),{preexisting:true});
  const before = structuredClone(f.db.rows);
  await assert.rejects(save(f,1),/already exists/);
  assert.deepEqual(f.db.rows,before);
});

test('verified historical exams use manual grading; removing a current key marker or modifying a historical paper fails closed',async()=>{
  const f = await setup();
  assert.deepEqual((await key(f,teacher,3,{examId:oldExamId})).answerKeys,{});
  assert.equal(f.byCollection('academy_exam_objective_keys').length,0);
  const old = f.db.rows.get(root+'/academy_examinations/'+oldExamId);
  await assert.rejects(verifiedKeys(f,{...old,title:'Forged legacy record'}),/exam_audit_integrity_failed/);
  await save(f,0,{answerKeys:keys});
  const {objectiveKey,...stripped} = f.db.rows.get(path);
  await assert.rejects(verifiedKeys(f,stripped),/exam_audit_integrity_failed/);
  await assert.rejects(verifiedKeys(f,{...stripped,institutionId:'another_tenant'}),/exam_key_integrity_failed/);
});
