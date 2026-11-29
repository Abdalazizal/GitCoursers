const test=require('node:test'),a=require('node:assert/strict'),L=require('../functions/lab_institution_logic.cjs');
test('empty analytics',()=>a.deepEqual(L.analytics([]),{attempts:0,students:0,reviewed:0,pending:0,averageScore:null,averageSeconds:null}));
test('pending excluded and students deduplicated',()=>a.deepEqual(L.analytics([{student:'a',state:'reviewed',score:80,elapsedSeconds:20},{student:'a',state:'pending_review',elapsedSeconds:40}]),{attempts:2,students:1,reviewed:1,pending:1,averageScore:80,averageSeconds:30}));
test('zero score counted',()=>a.equal(L.analytics([{student:'a',state:'reviewed',score:0}]).averageScore,0));
test('abandon consumes attempt',()=>a.deepEqual(L.abandon({count:2,active:{}}),{count:3}));
test('abandon without active denied',()=>a.throws(()=>L.abandon({count:2}),/conflict/));
