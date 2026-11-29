const {test}=require('node:test');const a=require('node:assert/strict');const {selectByKind,validateQuotas}=require('../functions/academy_exam_random_selection.cjs');
const rows=['essay','essay','practical','true_false'].map((kind,i)=>({question:{kind,id:String(i)}}));const draw=(i)=>i;
test('exact quotas and unique questions',()=>{const x=selectByKind(rows,{essay:2,practical:1},draw);a.equal(x.length,3);a.equal(new Set(x.map(r=>r.question.id)).size,3);a.equal(x.filter(r=>r.question.kind==='essay').length,2)});
test('does not mutate source',()=>{const before=JSON.stringify(rows);selectByKind(rows,{essay:1},draw);a.equal(JSON.stringify(rows),before)});
test('insufficient pool fails',()=>a.throws(()=>selectByKind(rows,{practical:2}),/insufficient/));
for(const q of [{},{unknown:1},{essay:-1},{essay:1.5},{essay:21},{essay:0},{essay:20,practical:1},null])test('reject '+JSON.stringify(q),()=>a.throws(()=>validateQuotas(q),/invalid_quotas/));
test('zero quota accepted alongside positive',()=>a.equal(selectByKind(rows,{essay:0,practical:1},draw).length,1));
