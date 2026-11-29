const {test}=require('node:test');const a=require('node:assert/strict');const L=require('../functions/lab_institution_logic.cjs');const row={owner:'teacher',title:'old',steps:['x']};
test('rename validates and trims',()=>a.deepEqual(L.renameTemplate(row,'teacher',{expectedTitle:'old',title:' new '}),{title:'new'}));
test('reject outsider',()=>a.throws(()=>L.renameTemplate(row,'other',{expectedTitle:'old',title:'new'}),/denied/));
test('reject stale title',()=>a.throws(()=>L.renameTemplate(row,'teacher',{expectedTitle:'older',title:'new'}),/conflict/));
test('reject blank',()=>a.throws(()=>L.renameTemplate(row,'teacher',{expectedTitle:'old',title:'  '}),/invalid/));
