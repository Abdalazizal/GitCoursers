'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_private_messages_logic.cjs');
const p=(uid,role,over={})=>({uid,role,emailVerified:true,disabled:false,institutionId:'school1',...over});
test('requests are exact and bounded',()=>{
  assert.equal(L.request({institutionId:'school1',action:'send',toEmail:'t@school.org',text:'سؤال عن الواجب'}).action,'send');
  assert.throws(()=>L.request({institutionId:'school1',action:'send',toEmail:'t@school.org',toUid:'u1',text:'x'}),/recipient/);
  assert.throws(()=>L.request({institutionId:'school1',action:'send',toUid:'u1',text:'زر https://evil.example'}),/text/);
  assert.throws(()=>L.request({institutionId:'school1',action:'send',toUid:'u1',text:'<b>x</b>'}),/text/);
  assert.throws(()=>L.request({institutionId:'school1',action:'inbox',extra:1}),/invalid_message_request/);
  assert.throws(()=>L.request({institutionId:'school1',action:'report',conversationId:'pm_'+'a'.repeat(48),seq:1,reason:'قصير'}),/reason/);
  assert.throws(()=>L.request({institutionId:'school1',action:'read',conversationId:'bad'}),/conversation/);
});
test('one conversation id for both directions, per institution',()=>{
  const a=L.conversationId('school1','u1','u2');
  assert.equal(a,L.conversationId('school1','u2','u1'));
  assert.notEqual(a,L.conversationId('school2','u1','u2'));
  assert.match(a,/^pm_[a-f0-9]{48}$/);
  assert.throws(()=>L.conversationId('school1','u1','u1'),/pair/);
});
test('students write to staff, never to other students; both verified in one institution',()=>{
  assert.equal(L.assertPair({inst:'school1',sender:p('s1','student'),recipient:p('t1','teacher')}),true);
  assert.equal(L.assertPair({inst:'school1',sender:p('t1','teacher'),recipient:p('a1','admin')}),true);
  assert.throws(()=>L.assertPair({inst:'school1',sender:p('s1','student'),recipient:p('s2','student')}),/students_not_allowed/);
  assert.throws(()=>L.assertPair({inst:'school1',sender:p('s1','student'),recipient:p('t1','teacher',{institutionId:'school2'})}),/unavailable/);
  assert.throws(()=>L.assertPair({inst:'school1',sender:p('s1','student'),recipient:p('t1','teacher',{disabled:true})}),/unavailable/);
  assert.throws(()=>L.assertPair({inst:'school1',sender:p('s1','student'),recipient:p('t1','teacher',{emailVerified:false})}),/unavailable/);
});
test('rate limit per sender per hour',()=>{
  const key=L.hourKey(Date.UTC(2026,10,29,10,15));
  assert.equal(key,'2026-11-29T10');
  let row=null;for(let i=0;i<L.MAX_PER_HOUR;i++)row=L.nextCount(row,key);
  assert.equal(row.count,L.MAX_PER_HOUR);
  assert.throws(()=>L.nextCount(row,key),/rate_limited/);
  assert.equal(L.nextCount(row,'2026-11-29T11').count,1,'new hour resets');
});
test('inbox rows count unread only for the recipient and shorten the preview',()=>{
  const long='م'.repeat(200);
  const theirs=L.inboxRow({conversationId:'c',other:'s1',otherLabel:'s1@x.org',text:long,fromSelf:false,nowMs:5,previous:{unread:2}});
  assert.equal(theirs.unread,3);assert.equal(theirs.lastText.length,118);
  assert.equal(L.inboxRow({conversationId:'c',other:'t1',text:'نعم',fromSelf:true,nowMs:5,previous:{unread:4}}).unread,0);
});
