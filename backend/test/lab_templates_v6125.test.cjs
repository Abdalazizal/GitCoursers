const test=require('node:test'),assert=require('node:assert/strict'),L=require('../functions/lab_institution_logic.cjs');
const row={...L.design({title:'A',description:'D',steps:['S'],criteria:[{title:'C',points:100}],timeSeconds:60,attemptLimit:2},'teacher'),published:true,revision:9,audience:['student'],answerKey:['answer']};
test('template resets publication and revision',()=>{const t=L.template(row,'teacher','B');assert.equal(t.published,false);assert.equal(t.revision,1);assert.equal(t.title,'B');});
test('template excludes roster',()=>assert.equal(L.template(row,'teacher','B').audience,undefined));
test('template retains grading',()=>assert.deepEqual(L.template(row,'teacher','B').answerKey,['answer']));
test('template denies outsider',()=>assert.throws(()=>L.template(row,'other','B'),/denied/));
test('template rejects missing title',()=>assert.throws(()=>L.template(row,'teacher',''),/invalid/));
test('template cursor validation',()=>{assert.equal(L.templatePage(null),null);assert.equal(L.templatePage('abc'),'abc');assert.throws(()=>L.templatePage('../x'),/invalid/);});
