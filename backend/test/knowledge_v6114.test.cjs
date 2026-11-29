const {test}=require('node:test');const a=require('node:assert/strict');const {mergeLines:m}=require('../functions/knowledge_collaboration_logic.cjs');
test('interleaved independent edits',()=>a.equal(m('a\nb\nc\nd\ne','A\nb\nc\nd\nE','a\nb\nC\nd\ne'),'A\nb\nC\nd\nE'));
test('identical edit deduplicated',()=>a.equal(m('a\nb\nc','A\nb\nc','A\nb\nC'),'A\nb\nC'));
test('no local edit',()=>a.equal(m('a','a','b'),'b'));
test('insertion and deletion',()=>a.equal(m('a\nb\nc\nd','a\nx\nb\nc\nd','a\nb\nc'),'a\nx\nb\nc'));
test('conflicting insertion',()=>a.throws(()=>m('a\nb','a\nx\nb','a\ny\nb'),/conflict/));
test('overlapping replacement',()=>a.throws(()=>m('a\nb\nc','a\nX\nc','a\nY\nc'),/conflict/));
test('Arabic lines',()=>a.equal(m('أ\nب\nج','أول\nب\nج','أ\nب\nآخر'),'أول\nب\nآخر'));
