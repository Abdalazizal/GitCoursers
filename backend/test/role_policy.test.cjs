'use strict';
const {test} = require('node:test');
const assert=require('node:assert/strict');
const {planRoleChange}=require('../functions/role_policy.cjs');
const base={uid:'user01',institutionId:'school01',role:'teacher',
  user:{uid:'user01',emailVerified:true,disabled:false,customClaims:{locale:'ar'}},
  operator:'admin.operator',ticket:'SHCA-REV-2026-0001'};
test('teacher role preserves unrelated signed claims',()=>{
  const p=planRoleChange(base);
  assert.deepEqual(p.claims,{locale:'ar',institutionId:'school01',role:'teacher'});
  assert.equal(p.secondApprover,null);
});
test('admin elevation requires an independent second approver',()=>{
  assert.throws(()=>planRoleChange({...base,role:'admin'}));
  assert.throws(()=>planRoleChange({...base,role:'admin',secondApprover:base.operator}));
  assert.equal(planRoleChange({...base,role:'admin',secondApprover:'admin.reviewer'}).role,'admin');
});
test('existing institution cannot be changed silently',()=>{
  assert.throws(()=>planRoleChange({...base,user:{...base.user,
    customClaims:{institutionId:'otherSchool',role:'student'}}}));
});
for(const [name,change] of [
  ['mismatched Auth user',{user:{...base.user,uid:'another01'}}],
  ['unverified user',{user:{...base.user,emailVerified:false}}],
  ['disabled user',{user:{...base.user,disabled:true}}],
  ['missing ticket',{ticket:''}],
  ['missing operator',{operator:''}],
  ['invalid institution',{institutionId:'../school'}],
  ['invalid UID',{uid:'a/b'}],
  ['unknown role',{role:'superuser'}],
]) test(`reject ${name}`,()=>assert.throws(()=>planRoleChange({...base,...change})));
