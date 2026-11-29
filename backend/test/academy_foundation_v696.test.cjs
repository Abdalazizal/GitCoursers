'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const P=require('../functions/academy_foundation_privacy_logic.cjs');
const auth={uid:'student-123',token:{}};
test('privacy requests validate supported kinds and strip notes',()=>{
 assert.deepEqual(P.request({kind:'access',note:'  طلب نسخة  '},auth),{uid:'student-123',kind:'access',note:'طلب نسخة'});
 for(const kind of ['correction','deletion','restriction'])assert.equal(P.request({kind},auth).kind,kind);
});
test('privacy payload rejects unknown keys and control characters',()=>{
 assert.throws(()=>P.request({kind:'access',uid:'other'},auth),/invalid_privacy_payload/);
 assert.throws(()=>P.request({kind:'access',note:'bad\u0000'},auth),/invalid_privacy_note/);
});
test('privacy review requires reason and valid transition',()=>{
 assert.equal(P.decision({id:'request1',status:'rejected',reason:'سبب إداري واضح'},auth).status,'rejected');
 assert.throws(()=>P.decision({id:'request1',status:'resolved',reason:'no'},auth),/invalid_privacy_reason/);
 assert.equal(P.canTransition('submitted','resolved'),false);
 assert.equal(P.canTransition('submitted','in_review'),true);
 assert.equal(P.canTransition('in_review','resolved'),true);
 assert.equal(P.canTransition('resolved','in_review'),false);
});
