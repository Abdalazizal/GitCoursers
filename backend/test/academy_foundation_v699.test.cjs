'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_foundation_admin_logic.cjs');
test('exact user lookup accepts uid',()=>assert.deepEqual(L.validateUserLookup({uid:'abc_123'}),{uid:'abc_123'}));
test('exact user lookup accepts normalized email',()=>assert.deepEqual(L.validateUserLookup({email:'Test@Example.org'}),{email:'test@example.org'}));
test('exact user lookup rejects arbitrary search and injected fields',()=>{
 for(const data of [{query:'student'},{uid:'abc',email:'a@b.co'},{email:'bad'},{}])
  assert.throws(()=>L.validateUserLookup(data));
});
test('summary scanning bounded by default',()=>assert.equal(L.validateSummaryPages({}),20));
test('summary scanning allows configurable bounded page count',()=>{
 assert.equal(L.validateSummaryPages({maxPages:50}),50);
 for(const data of [{maxPages:0},{maxPages:51},{maxPages:1.5},{maxPages:'20'},{maxPages:2,other:1}])
  assert.throws(()=>L.validateSummaryPages(data));
});
test('admin actions require verified platform root',()=>{
 assert.throws(()=>L.assertRoot({uid:'abc',token:{platformRoot:true,email_verified:false}}));
 assert.equal(L.assertRoot({uid:'abc',token:{platformRoot:true,email_verified:true}}),'abc');
});
