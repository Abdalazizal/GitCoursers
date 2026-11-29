'use strict';
const {test}=require('node:test'),a=require('node:assert/strict'),P=require('../scripts/workspace-archive-plan.cjs'),C=require('../scripts/workspace-archive-contract.cjs');
const raw=collections=>JSON.stringify({schemaVersion:3,collections});
const local=raw({notes:[{id:'a',title:'old'},{id:'b'},{id:'c',x:{z:2,a:1}}],only:[{id:'l'}]}),source=raw({notes:[{id:'a',title:'new'},{id:'d'},{id:'c',x:{a:1,z:2}}],other:[{id:'s'}]});
test('preview distinguishes conflicts and retains target-only sections',()=>{a.deepEqual(P.preview(local,source).totals,{added:2,retained:2,same:1,conflicts:1});});
test('default merge refuses unresolved conflicts',()=>a.throws(()=>P.merge(local,source),/conflict/));
test('explicit choices preserve all unrelated rows and sections',()=>{for(const choice of ['local','source']){const v=C.parse(P.merge(local,source,choice)).collections;a.equal(v.notes.length,4);a.equal(v.notes.find(r=>r.id==='a').title,choice==='local'?'old':'new');a.equal(v.other[0].id,'s');a.equal(v.only[0].id,'l');}});
test('empty source section never erases a target',()=>{a.equal(C.parse(P.merge(local,raw({notes:[]}))).collections.notes.length,3);});
