'use strict';
const {test}=require('node:test');const a=require('node:assert/strict');const {previewByKind,selectByKind}=require('../functions/academy_exam_random_selection.cjs');
for(const fn of [previewByKind,selectByKind]) {
 test(fn.name+' rejects duplicate candidates',()=>a.throws(()=>fn([{id:'a',question:{kind:'essay'}},{id:'a',question:{kind:'essay'}}],{essay:2}),/duplicate_bank_selection/));
 test(fn.name+' rejects malformed candidates',()=>a.throws(()=>fn([null],{essay:1}),/invalid_bank_selection/));
 test(fn.name+' accepts distinct candidates',()=>a.ok(fn([{id:'a',question:{kind:'essay'}},{id:'b',question:{kind:'essay'}}],{essay:2})));
}
