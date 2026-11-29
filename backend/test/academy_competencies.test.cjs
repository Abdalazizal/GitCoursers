'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const S=require('../functions/academy_competencies_logic.cjs');
const {run}=require('../functions/academy_competencies_transaction.cjs');
const profile=()=>({kind:'skill',domain:'رياضيات',title:'حل المعادلات',description:'اختبار فهم وتطبيق',
  outcomes:['يتعرف المتعلم على المعادلة','يحلها بدقة'],
  rubric:[{id:'accuracy',title:'الدقة',description:'خطوات صحيحة',weight:60},
    {id:'reasoning',title:'الاستدلال',description:'تفسير الحل',weight:40}],
  levels:[{title:'أساسي',threshold:40},{title:'متقن',threshold:70},{title:'خبير',threshold:100}],
  lessonIds:['lesson_1'],quizIds:['quiz_1','quiz_2'],prerequisiteIds:[],
  minimumEvidence:2,passingScore:70});
test('skill and competency schema with weighted rubrics and ordered mastery levels',()=>{
  assert.deepEqual(S.profile(profile()),profile());
  assert.equal(S.profile({...profile(),kind:'competency'}).kind,'competency');
  assert.throws(()=>S.profile({...profile(),rubric:[{id:'x',title:'X',weight:99}]}),/invalid_rubric_weights/);
  assert.throws(()=>S.profile({...profile(),levels:[{title:'م',threshold:100},{title:'ن',threshold:99}]}),/invalid_mastery_levels/);
  assert.throws(()=>S.profile({...profile(),quizIds:['quiz_1','quiz_1']}),/invalid_competency_profile/);
  assert.throws(()=>S.profile({...profile(),lessonIds:['../other']}),/invalid_competency_profile/);
});
test('draft permits missing evidence without presenting it as mastered',()=>{
  const d=S.profile({...profile(),lessonIds:[],quizIds:[]});
  assert.equal(d.quizIds.length,0);
  assert.equal(d.minimumEvidence,2);
});
test('formative mastery requires verified minimum and never guesses unattempted grades',()=>{
  const row={...profile(),competencyId:'s1',status:'published'};
  const missing=S.mastery(row,[{quizId:'quiz_1',bestPercentage:90}]);
  assert.equal(missing.complete,false);assert.equal(missing.score,null);assert.equal(missing.mastered,false);
  const passed=S.mastery(row,[{quizId:'quiz_1',bestPercentage:80},{quizId:'quiz_2',bestPercentage:70}]);
  assert.equal(passed.mastered,true);assert.equal(passed.score,75);assert.equal(passed.level,'متقن');
  assert.equal(S.mastery(row,[{quizId:'quiz_1',bestPercentage:40},{quizId:'quiz_2',bestPercentage:70}]).mastered,false);
  assert.throws(()=>S.mastery(row,[{quizId:'quiz_1',bestPercentage:70},{quizId:'quiz_1',bestPercentage:70}]),/competency_evidence_invalid/);
  assert.throws(()=>S.mastery(row,[{quizId:'unknown',bestPercentage:99}]),/competency_evidence_invalid/);
});
test('immutable receipt digest distinguishes any domain edit but not server timestamp fields',()=>{
  const row={...profile(),courseId:'c1',revision:1,status:'draft',ownerUid:'t',createdAt:'timestamp'};
  assert.equal(S.digest({...row,updatedAt:'later'}),S.digest(row));
  assert.notEqual(S.digest({...row,title:'Edited'}),S.digest(row));
});
test('reject missing auth before any Firestore access',async()=>{
  let touched=false;
  const db={collection(){touched=true;throw Error('never');}};
  await assert.rejects(run({db,input:{institutionId:'school_1',courseId:'course_1',action:'list'},auth:null}),/permission_denied/);
  assert.equal(touched,false);
});
test('staff CSV neutralizes spreadsheet formula injection and is explicitly a page export',()=>{
  const sample=[{id:'skill_1',kind:'skill',domain:'رياضيات',title:'=HYPERLINK("https://example.org")',
    status:'draft',lessonIds:[],quizIds:[],passingScore:70,revision:1}];
  const csv=S.csv(sample);
  assert.ok(csv.startsWith('\ufeff'));
  assert.match(csv,/"'=HYPERLINK\(""https:\/\/example\.org""\)"/);
  assert.equal(csv.split('\r\n').length,2);
});
test('receipt digest remains deterministic when Firestore reorders map keys',()=>{
  const nested={b:1,a:2};
  assert.equal(S.digest({status:'draft',title:'A',nested}),
    S.digest({nested:{a:2,b:1},title:'A',status:'draft'}));
});
