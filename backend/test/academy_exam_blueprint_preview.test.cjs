const {test}=require('node:test'); const assert=require('node:assert/strict');
const {previewByKind}=require('../functions/academy_exam_random_selection.cjs');
test('reports shortages without drawing questions',()=>{const r=previewByKind([{question:{kind:'essay'}}],{essay:2,true_false:1});assert.equal(r.feasible,false);assert.equal(r.requested,3);assert.equal(r.distribution.find(x=>x.kind==='essay').shortage,1)});
test('accepts feasible distribution',()=>assert.equal(previewByKind([{question:{kind:'essay'}}],{essay:1}).feasible,true));
test('rejects invalid quotas',()=>assert.throws(()=>previewByKind([],{essay:21}),/invalid_quotas/));
