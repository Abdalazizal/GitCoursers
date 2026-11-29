const {test}=require('node:test');const assert=require('node:assert/strict');const {mergeLines}=require('../functions/knowledge_collaboration_logic.cjs');
test('large insertion does not exceed argument stack',()=>{const inserted='x\n'.repeat(140000);assert.equal(mergeLines('a\nb\nc', 'a\n'+inserted+'b\nc','a\nb\nC'),'a\n'+inserted+'b\nC');});
test('adjacent independent edits retain both',()=>assert.equal(mergeLines('a\nb\nc','A\nb\nc','a\nB\nc'),'A\nB\nc'));
