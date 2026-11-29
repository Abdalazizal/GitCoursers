'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const A=require('../functions/academy_backfill_plan_advance.cjs');
const C=require('../functions/academy_backfill_plan_contract.cjs');
const digest='a'.repeat(64);
test('plan preview excludes capacity-blocked and failed rows, marks partial and counts only eligible awards',()=>{
 const pending=A.makePending({nextCursor:'next',scanned:5,excluded:1,partial:false,items:[{status:'preview',studentUid:'s1',canClaim:true,eligible:2,points:20,previewDigest:digest},{status:'preview',studentUid:'s2',canClaim:false,eligible:1,points:10,previewDigest:digest},{status:'audit_required',studentUid:'s3'},{status:'preview',studentUid:'s4',canClaim:true,eligible:0,points:0,previewDigest:digest}]});
 assert.deepEqual(pending.students,[{studentUid:'s1',previewDigest:digest}]);assert.equal(pending.points,20);assert.equal(pending.blocked,2);assert.equal(pending.partial,true);
 const row={...C.create({institutionId:'instA',courseId:'c1',cohortId:'h1',reason:'A valid administrative reason'},'root',1800000000000),status:'pending',lessonId:'l1',pending};
 const advanced=A.advance(row,{claimed:1,points:10,partial:true},false);assert.equal(advanced.counts.blocked,2);assert.equal(advanced.counts.partial,1);assert.equal(advanced.counts.claimed,1);assert.equal(advanced.rosterCursor,'next');assert.equal(advanced.lessonId,'l1');
});
test('skipping a pending page records skip without claiming preview values',()=>{const pending=A.makePending({nextCursor:null,scanned:1,excluded:0,partial:false,items:[{status:'preview',studentUid:'s1',canClaim:true,eligible:2,points:20,previewDigest:digest}]});const row={...C.create({institutionId:'instA',courseId:'c1',cohortId:'h1',reason:'A valid administrative reason'},'root',1800000000000),status:'pending',lessonId:'l1',pending};const next=A.advance(row,null,true);assert.equal(next.counts.skipped,1);assert.equal(next.counts.points,0);assert.equal(next.lessonCursor,'l1');assert.equal(next.lessonId,null);});
