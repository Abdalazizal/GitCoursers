const test=require('node:test');const assert=require('node:assert/strict');const L=require('../functions/knowledge_collaboration_logic.cjs');
const row={owner:'a',recipient:'b',role:'edit',revision:3,title:'new',markdown:'new',revoked:false};const base={revision:1,title:'old',markdown:'old'};const data={revision:1,expectedRevision:3};
test('restore creates new revision preserving permissions',()=>assert.deepEqual(L.restoreRevision(row,base,data,'a'),{...row,title:'old',markdown:'old',revision:4,lastEditor:'a'}));
test('editor cannot restore',()=>assert.throws(()=>L.restoreRevision(row,base,data,'b'),/denied/));
test('stale restore rejected',()=>assert.throws(()=>L.restoreRevision(row,base,{...data,expectedRevision:2},'a'),/conflict/));
test('missing history rejected',()=>assert.throws(()=>L.restoreRevision(row,null,data,'a'),/invalid/));
test('wrong history rejected',()=>assert.throws(()=>L.restoreRevision(row,{...base,revision:2},data,'a'),/invalid/));
test('revoked restore rejected',()=>assert.throws(()=>L.restoreRevision({...row,revoked:true},base,data,'a'),/denied/));
test('revision validation',()=>{for(const revision of [0,-1,1.2,'1',null])assert.throws(()=>L.historyRevision({revision}),/invalid/);assert.equal(L.historyRevision({revision:1}),1);});
