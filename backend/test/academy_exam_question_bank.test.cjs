'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {setup, people, institutionId, departmentId, root} = require('./fixtures/exam_workflow.cjs');
const {runExamQuestionBank} = require('../functions/academy_exam_question_bank.cjs');
const D = require('../functions/academy_department_enterprise_logic.cjs');
const T = require('../functions/academy_department_enterprise_transaction.cjs');
const E = require('../functions/academy_examination_logic.cjs');

const {teacher, student, reviewer} = people;
function call(f, auth, action, fields = {}) {
  return runExamQuestionBank({db: f.db, auth, getUser: f.getUser, now: f.now,
    input: {institutionId, departmentId, action, expectedActorUid: auth.uid, ...fields}});
}
const question = (id, overrides = {}) => ({id, kind: 'essay', stem: 'اشرح الفكرة', points: 4,
  outcomeIds: ['outcome_1'], options: [], rubric: 'صحة التفسير', ...overrides});
const save = (f, q, revision = 0, scope = {}) =>
  call(f, teacher, 'save', {question: q, expectedRevision: revision, ...scope});

test('all five question kinds are normalized and round-trip through the staff bank', async () => {
  const f = await setup();
  const kinds = ['multiple_choice', 'true_false', 'short_answer', 'essay', 'practical'];
  for (const [index,kind] of kinds.entries()) {
    const q = question('q'+index, {stem: '  نص السؤال  ', kind, outcomeIds: ['a', 'a'],
      options: kind === 'multiple_choice' ? ['  أ ', 'ب'] : []});
    const result = await save(f,q);
    assert.equal(result.revision,1);
    assert.equal(result.status,'active');
    assert.deepEqual(result.question.outcomeIds,['a']);
    assert.equal(result.question.stem,'نص السؤال');
    if (kind === 'multiple_choice') assert.deepEqual(result.question.options,['أ','ب']);
    if (['multiple_choice','true_false'].includes(kind)) assert.equal(result.question.rubric,null);
    assert.deepEqual(await call(f,reviewer,'get',{questionId:q.id}),result);
  }
  const page = await call(f,teacher,'list',{kind:'true_false'});
  assert.deepEqual(page.items.map(row=>row.question.id),['q1']);
  assert.equal(page.nextCursor,null);
});

test('archive and restore preserve every revision with its canonical digest and prior link',async()=>{
  const f=await setup();
  const original=await save(f,question('q'));
  await save(f,question('q',{stem:'changed'}),1);
  await call(f,teacher,'archive',{questionId:'q',expectedRevision:2});
  assert.deepEqual((await call(f,teacher,'list')).items,[]);
  assert.equal((await call(f,teacher,'list',{status:'archived'})).items[0].revision,3);
  await assert.rejects(save(f,question('q'),3),/question_archived/);
  await call(f,teacher,'restore',{questionId:'q',expectedRevision:3});
  await assert.rejects(call(f,teacher,'restore',{questionId:'q',expectedRevision:4}),/invalid_transition/);
  const audits=f.byCollection('academy_exam_question_bank_audit').sort((a,b)=>a.snapshot.revision-b.snapshot.revision);
  assert.deepEqual(audits.map(a=>a.snapshot.action),['save','save','archive','restore']);
  assert.deepEqual(audits.map(a=>a.snapshot.status),['active','active','archived','active']);
  assert.deepEqual(audits[0].snapshot.question,original.question);
  const predecessor = [...f.db.rows.keys()].find(p=>p.includes('/academy_exam_question_bank_audit/') && p.endsWith('_r3'));
  f.db.rows.delete(predecessor);
  await assert.rejects(call(f,teacher,'get',{questionId:'q'}),/bank_integrity_failed/);
  assert.deepEqual(audits.map(a=>a.snapshot.priorDigest),[null,...audits.slice(0,-1).map(a=>a.digest)]);
  for(const event of audits) assert.equal(D.digestState(event.snapshot),event.digest);
});

test('search pages retain ID order and continue across a page with no text matches',async()=>{
  const f=await setup();
  for(let i=19;i>=0;i--){
    const id='q'+String(i).padStart(2,'0');
    await save(f,question(id,{stem:i>=16?'إِحْصَاءٌ تَطْبِيقِيّ':'مقرر آخر',outcomeIds:['Outcome_'+id]}));
  }
  const first=await call(f,teacher,'list',{search:'احصاء'});
  assert.deepEqual(first,{items:[],nextCursor:'q15'});
  const second=await call(f,teacher,'list',{cursor:first.nextCursor,search:'احصاء'});
  assert.deepEqual(second.items.map(v=>v.question.id),['q16','q17','q18','q19']);
  assert.equal(second.nextCursor,null);
  assert.equal((await call(f,teacher,'list',{search:' outcome_Q03 '})).items[0].question.id,'q03');
  assert.equal((await call(f,teacher,'list',{search:'Q04'})).items[0].question.id,'q04');
});

test('a pick revalidates every current revision in one snapshot and preserves insertion order',async()=>{
  const f=await setup();
  await save(f,question('q1'));await save(f,question('q2'));
  const rows=[{questionId:'q2',expectedRevision:1},{questionId:'q1',expectedRevision:1}];
  const picked=await call(f,teacher,'pick',{rows});
  assert.deepEqual(picked.items.map(v=>v.question.id),['q2','q1']);
  const base = (await f.db.collection('institutions').doc(institutionId).collection('academy_examinations')
    .doc('exam_algebra').get()).data();
  const exam=E.buildExam({...base,questions:picked.items.map(v=>v.question),outcomeIds:['outcome_1']});
  await save(f,question('q2',{stem:'edited after choosing'}),1);
  await assert.rejects(call(f,teacher,'pick',{rows}),/revision_conflict/);
  await call(f,teacher,'archive',{questionId:'q1',expectedRevision:1});
  await assert.rejects(call(f,teacher,'pick',{rows:[{questionId:'q2',expectedRevision:2},
    {questionId:'q1',expectedRevision:2}]}),/question_archived/);
  assert.deepEqual(exam.questions.map(q=>q.stem),['اشرح الفكرة','اشرح الفكرة']);
  await assert.rejects(call(f,teacher,'pick',{rows:[rows[0],rows[0]]}),/duplicate_question/);
});

test('stale or concurrent saves cannot overwrite another editor or append duplicate history',async()=>{
  const f=await setup();
  const results=await Promise.allSettled([save(f,question('q')),save(f,question('q',{points:9}))]);
  assert.deepEqual(results.map(r=>r.status).sort(),['fulfilled','rejected']);
  assert.match(results.find(r=>r.status==='rejected').reason.message,/revision_conflict/);
  const stored=await call(f,teacher,'get',{questionId:'q'});
  await assert.rejects(call(f,reviewer,'archive',{questionId:'q',expectedRevision:0}),/revision_conflict/);
  assert.deepEqual(await call(f,teacher,'get',{questionId:'q'}),stored);
  assert.equal(f.byCollection('academy_exam_question_bank_audit').length,1);
});

test('same local question ID in two departments remains distinct and ungranted staff cannot list or pick it',async()=>{
  const f=await setup();
  const other='dept_other';
  f.db.put(root+'/academy_catalog/'+other,{...f.db.rows.get(root+'/academy_catalog/'+departmentId),recordId:other});
  const key=T.accessKey(other,teacher.uid);
  const grant={institutionId,departmentId:other,userUid:teacher.uid,active:true,rights:['view','edit']};
  f.db.put(root+'/academy_department_access/'+key,grant);
  await save(f,question('q'));
  await save(f,question('q',{stem:'other question'}),0,{departmentId:other});
  assert.equal((await call(f,teacher,'list',{departmentId:other})).items[0].question.stem,'other question');
  assert.equal((await call(f,teacher,'get',{questionId:'q'})).question.stem,'اشرح الفكرة');
  await assert.rejects(call(f,reviewer,'list',{departmentId:other}),/permission_denied/);
  await assert.rejects(call(f,reviewer,'pick',{departmentId:other,rows:[{questionId:'q',expectedRevision:1}]}),/permission_denied/);
  f.db.put(root+'/academy_department_access/'+key,{...grant,rights:['view']});
  assert.equal((await call(f,teacher,'pick',{departmentId:other,rows:[{questionId:'q',expectedRevision:1}]})).items.length,1);
  await assert.rejects(save(f,question('q'),1,{departmentId:other}),/permission_denied/);
  f.db.put(root+'/academy_department_access/'+key,{...grant,active:false});
  await assert.rejects(call(f,teacher,'get',{departmentId:other,questionId:'q'}),/permission_denied/);
});

test('student, unaffiliated and disabled staff and a changed app account cannot access bank content',async()=>{
  const f=await setup();
  await assert.rejects(call(f,student,'save',{expectedRevision:0,question:question('q')}),/permission_denied/);
  await assert.rejects(call(f,student,'list'),/permission_denied/);
  await assert.rejects(call(f,teacher,'list',{institutionId:'other_school'}),/permission_denied/);
  await assert.rejects(call(f,teacher,'list',{expectedActorUid:reviewer.uid}),/permission_denied/);
  f.identities.get(teacher.uid).disabled=true;
  await assert.rejects(call(f,teacher,'list'),/permission_denied/);
  f.identities.get(teacher.uid).disabled=false;
  f.identities.get(teacher.uid).customClaims.role='student';
  await assert.rejects(call(f,teacher,'list'),/permission_denied/);
  f.db.put(root+'/academy_catalog/'+departmentId,
    {...f.db.rows.get(root+'/academy_catalog/'+departmentId),status:'retired'});
  await assert.rejects(call(f,reviewer,'list'),/department_not_published/);
});

test('malformed questions, grading keys, unsafe cursor and unbounded selections are rejected',async()=>{
  const f=await setup();
  const invalid=[
    question('q',{outcomeIds:[]}),question('q',{answerKey:'A'}),question('__name__'),
    question('q',{kind:'multiple_choice',options:['x',' x ']}),question('q',{points:0}),
    question('q',{rubric:''}),question('q',{stem:'س'.repeat(25000)}),
  ];
  for(const q of invalid) await assert.rejects(save(f,q));
  await assert.rejects(call(f,teacher,'pick',{rows:[]}),/invalid_bank_selection/);
  await assert.rejects(call(f,teacher,'pick',{rows:Array.from({length:21},(_,i)=>({questionId:'q'+i,expectedRevision:1}))}),/invalid_bank_selection/);
  await assert.rejects(call(f,teacher,'list',{cursor:'../dept'}),/invalid_identifier/);
  await assert.rejects(call(f,teacher,'list',{search:'S'.repeat(101)}),/invalid_bank_filter/);
  await assert.rejects(call(f,teacher,'list',{asRole:'admin'}),/invalid_bank_request/);
  assert.equal(f.byCollection('academy_exam_question_bank').length,0);
  assert.equal(f.byCollection('academy_exam_question_bank_audit').length,0);
});

test('missing or divergent audit proof blocks both content disclosure and subsequent archive',async()=>{
  const f=await setup();
  await save(f,question('q'));
  const [path] = [...f.db.rows.keys()].filter(key=>key.includes('/academy_exam_question_bank_audit/'));
  const receipt = f.db.rows.get(path);
  f.db.put(path,{...receipt,snapshot:{...receipt.snapshot,actorUid:'stranger'}});
  await assert.rejects(call(f,teacher,'list'),/bank_integrity_failed/);
  f.db.rows.delete(path);
  await assert.rejects(call(f,teacher,'pick',{rows:[{questionId:'q',expectedRevision:1}]}),/bank_integrity_failed/);
  await assert.rejects(call(f,teacher,'archive',{questionId:'q',expectedRevision:1}),/bank_integrity_failed/);
  assert.equal(f.byCollection('academy_exam_question_bank')[0].revision,1);
});

test('random candidate pool accepts 21 rows while manual insertion rejects them', async()=>{const f=await setup();const rows=[];for(let i=0;i<21;i++){const id='pool_'+i;await save(f,question(id));rows.push({questionId:id,expectedRevision:1});}const result=await call(f,teacher,'randomPick',{rows,count:20});assert.equal(result.items.length,20);assert.equal(new Set(result.items.map(x=>x.question.id)).size,20);await assert.rejects(call(f,teacher,'pick',{rows}));await assert.rejects(call(f,teacher,'randomPick',{rows,count:21}));});
