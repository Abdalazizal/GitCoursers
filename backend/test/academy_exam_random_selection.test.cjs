'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {selectRandom} = require('../functions/academy_exam_random_selection.cjs');
test('selection is unique and leaves input unchanged', () => {const a=[1,2,3,4]; const b=selectRandom(a,3,(_lo,hi)=>hi-1); assert.equal(new Set(b).size,3); assert.deepEqual(a,[1,2,3,4]);});
test('rejects invalid counts',()=>{for(const n of [0,-1,3,1.5]) assert.throws(()=>selectRandom([1,2],n));});
test('can select entire pool',()=>assert.deepEqual(selectRandom([1,2],2,lo=>lo),[1,2]));
test('rejects invalid draw',()=>assert.throws(()=>selectRandom([1],1,()=>2)));
