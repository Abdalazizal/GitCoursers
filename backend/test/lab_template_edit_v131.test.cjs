const {test}=require('node:test');const a=require('node:assert/strict');const L=require('../functions/lab_institution_logic.cjs');
const d={title:'T',description:'D',steps:['S'],criteria:[{title:'C',points:100}],timeSeconds:60,attemptLimit:2};
const row=L.design(d,'teacher');
test('template edit increments revision and validates key',()=>{const n=L.editTemplate(row,'teacher',{...d,expectedRevision:1,answerKey:['yes']});a.equal(n.revision,2);a.deepEqual(n.answerKey,['yes']);a.equal(row.revision,1)});
test('reject unauthorized, stale and invalid edits',()=>{a.throws(()=>L.editTemplate(row,'other',{...d,expectedRevision:1}),/denied/);a.throws(()=>L.editTemplate(row,'teacher',{...d,expectedRevision:2}),/conflict/);a.throws(()=>L.editTemplate(row,'teacher',{...d,expectedRevision:1,answerKey:[]}),/invalid/)});
