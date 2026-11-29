'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/lab_institution_logic.cjs');
const row={owner:'t1',title:'معايرة',description:'وصف',steps:['أ','ب'],criteria:[{title:'دقة',points:60},{title:'تقرير',points:40}],
  timeSeconds:600,attemptLimit:3,published:false,revision:2,answerKey:['نموذج 1','نموذج 2']};
const edit=(over={})=>({title:'معايرة 2',description:'وصف جديد',steps:['أ','ب','ج'],criteria:row.criteria,timeSeconds:900,attemptLimit:2,expectedRevision:2,answerKey:['ن1','ن2'],...over});
test('owner reads the full template with its revision',()=>{
  const v=L.templateView('tpl_1',row,'t1');
  assert.equal(v.revision,2);assert.deepEqual(v.answerKey,row.answerKey);assert.equal(v.steps.length,2);
  assert.throws(()=>L.templateView('tpl_1',row,'other'),/denied/);
  assert.throws(()=>L.templateView('bad/id',row,'t1'),/invalid/);
});
test('edit bumps the revision and validates design and answer key',()=>{
  const next=L.editTemplate(row,'t1',edit());
  assert.equal(next.revision,3);assert.equal(next.timeSeconds,900);assert.deepEqual(next.answerKey,['ن1','ن2']);
  assert.equal(L.editTemplate(row,'t1',edit({answerKey:null})).answerKey,null);
});
test('stale revision, wrong owner, bad points or mismatched key are refused',()=>{
  assert.throws(()=>L.editTemplate(row,'t1',edit({expectedRevision:1})),/conflict/);
  assert.throws(()=>L.editTemplate(row,'x',edit()),/denied/);
  assert.throws(()=>L.editTemplate(row,'t1',edit({criteria:[{title:'دقة',points:50}]})),/invalid/);
  assert.throws(()=>L.editTemplate(row,'t1',edit({answerKey:['واحد']})),/invalid/);
});
