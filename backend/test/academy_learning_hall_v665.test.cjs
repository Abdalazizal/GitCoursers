'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const Logic=require('../functions/academy_learning_hall_insights_logic.cjs');
const {runInsights}=require('../functions/academy_learning_hall_insights_transaction.cjs');
const auth=(role)=>({uid:'user123',token:{institutionId:'school123',role,email_verified:true}});
const fakeDb=()=>({
  collectionGroup:()=>({where:()=>({where:()=>({where:(_key,_op,status)=>({
    count:()=>({get:async()=>({data:()=>({count:status==='published'?8:2})})}),
  })})})}),
  collection:()=>({doc:()=>({collection:(name)=>({
    count:()=>({get:async()=>({data:()=>({count:name.includes('sessions')?4:3})})}),
  })})}),
});
test('rejects unknown fields and invalid action',()=>{
  assert.throws(()=>Logic.request({institutionId:'school123',action:'summary',ownerUid:'victim'}));
  assert.throws(()=>Logic.request({institutionId:'school123',action:'dump'}));
});
test('rejects students and teachers',async()=>{
  for(const role of ['student','teacher'])await assert.rejects(
    runInsights({db:fakeDb(),auth:auth(role),input:{institutionId:'school123',action:'summary'}}),/permission_denied/);
});
test('admin receives aggregate counts without student identifiers',async()=>{
  const data=await runInsights({db:fakeDb(),auth:auth('admin'),
    input:{institutionId:'school123',action:'summary'},now:()=>new Date('2026-11-23T00:00:00Z')});
  assert.equal(data.discussion.published,8);
  assert.equal(data.scheduledSessionRecords,4);
  assert.equal(data.reportedItems,3);
  assert.equal(JSON.stringify(data).includes('user123'),false);
  assert.equal(data.scope,'operational_non_official');
});
test('invalid counts fail closed',()=>assert.throws(()=>Logic.result({pending:-1},'now')));
