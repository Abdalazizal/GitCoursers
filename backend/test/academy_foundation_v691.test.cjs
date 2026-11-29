'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_foundation_admin_logic.cjs');
const root={uid:'root1',token:{email_verified:true,platformRoot:true}};
test('root requires verified dedicated platform claim',()=>{
  for(const a of [null,{uid:'a',token:{platformRoot:true}},{uid:'a',token:{email_verified:true,role:'admin'}}])assert.throws(()=>L.assertRoot(a));
  assert.equal(L.assertRoot(root),'root1');
});
test('role updates disallow self escalation and unapproved admins',()=>{
  assert.throws(()=>L.roleChange({uid:'root1',role:'admin'},root));
  assert.throws(()=>L.roleChange({uid:'u2',role:'admin'},root));
  assert.equal(L.roleChange({uid:'u2',role:'admin',approvalTicket:'SHCA-12345678'},root).role,'admin');
  assert.throws(()=>L.roleChange({uid:'u2',role:'platformRoot'},root));
});
test('account controls reject self lockout and malformed requests',()=>{
  assert.throws(()=>L.accountChange({uid:'root1',disabled:true},root));
  assert.throws(()=>L.accountChange({uid:'other',disabled:'true'},root));
  assert.equal(L.accountChange({uid:'other',disabled:true},root).disabled,true);
});
test('settings use a bounded allowlist',()=>{
  assert.throws(()=>L.validateSetting('platformRoot',true));
  assert.throws(()=>L.validateSetting('supportEmail','x'.repeat(200)));
  assert.deepEqual(L.validateSetting('registrationEnabled',false),{key:'registrationEnabled',value:false});
});
test('directory exposes no password or custom claims',()=>{
  const u=L.sanitizeUser({uid:'u1',email:'a@b.com',customClaims:{role:'teacher',platformRoot:true},passwordHash:'secret'});
  assert.equal(u.role,'teacher');assert.equal(u.passwordHash,undefined);assert.equal(u.platformRoot,undefined);
});
