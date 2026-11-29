const {test}=require('node:test');const a=require('node:assert/strict');const L=require('../functions/lab_institution_logic.cjs');const lab={owner:'t',audience:['a','b'],published:true,revision:2};
test('roster distinct and missing',()=>{const r=L.rosterReport(lab,'t',[{student:'a'},{student:'a'},{student:'old'}]);a.equal(r.completion,50);a.equal(r.students[0].attempts,2);a.equal(r.students[1].attempts,0);});
test('best reviewed score',()=>a.equal(L.rosterReport(lab,'t',[{student:'a',state:'reviewed',score:90},{student:'a',state:'reviewed',score:20}]).students[0].bestScore,90));
test('empty roster',()=>a.equal(L.rosterReport({...lab,audience:[]},'t',[]).completion,null));
test('report denied',()=>a.throws(()=>L.rosterReport(lab,'a',[]),/denied/));
test('repeat publish preserves revision',()=>a.equal(L.publishOnce(lab,'t').revision,2));
test('first publish increments revision',()=>a.equal(L.publishOnce({...lab,published:false},'t').revision,3));
