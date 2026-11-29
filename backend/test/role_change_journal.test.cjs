'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {roleReceiptId,reserveRoleChange,finalizeRoleChange} =
  require('../functions/role_change_journal.cjs');
const plan = {uid:'student001',institutionId:'school01',role:'teacher',
  operator:'principal01',ticket:'SHCA-2026-TEST-A001',previousRole:'student',
  secondApprover:null};
function db() {
  const rows = new Map();
  return {rows,collection:name=>({doc:id=>({id:`${name}/${id}`,
    update:async function(value) {const current=rows.get(this.id);
      if(!current) throw new Error('missing'); rows.set(this.id,{...current,...value});}})}),
  runTransaction:async cb => {
    const ops=[];
    const r=await cb({get:async ref => rows.has(ref.id)?
      {exists:true,data:()=>rows.get(ref.id)}:{exists:false},
      create:(ref,data)=>ops.push([ref.id,data])});
    for(const [key,data] of ops) rows.set(key,data);
    return r;
  }};
}
const stamp=()=>new Date('2026-11-19T00:00:00Z');
test('write-ahead receipt precedes any Auth change',async()=>{
  const store=db();
  const {path}=await reserveRoleChange(store,plan,'demo-shca-rules',stamp);
  assert.equal(store.rows.get(path.id).status,'pending');
  await finalizeRoleChange(path,'committed',stamp,'audit-finalization');
  assert.equal(store.rows.get(path.id).status,'committed');
  assert.equal(store.rows.size,1);
});
test('same ticket may not be silently replayed',async()=>{
  const store=db();
  await reserveRoleChange(store,plan,'demo-shca-rules',stamp);
  await assert.rejects(reserveRoleChange(store,plan,'demo-shca-rules',stamp),
    /already reserved/);
});
test('interrupted role change leaves a recoverable receipt',async()=>{
  const store=db();
  const {path}=await reserveRoleChange(store,plan,'demo-shca-rules',stamp);
  await finalizeRoleChange(path,'reconcile_required',stamp,'auth-update');
  assert.equal(store.rows.get(path.id).stage,'auth-update');
  assert.equal(store.rows.get(path.id).status,'reconcile_required');
  await assert.rejects(reserveRoleChange(store,plan,'demo-shca-rules',stamp));
});
test('single-use ticket cannot be repurposed for another user or role',()=>{
  assert.equal(roleReceiptId(plan,'demo-shca-rules'),
    roleReceiptId({...plan,role:'admin'},'demo-shca-rules'));
  assert.equal(roleReceiptId(plan,'demo-shca-rules'),
    roleReceiptId({...plan,uid:'another_student'},'demo-shca-rules'));
  assert.notEqual(roleReceiptId(plan,'demo-shca-rules'),
    roleReceiptId(plan,'demo-another-project'));
});
test('invalid finalization states fail closed',async()=>{
  const store=db();const {path}=await reserveRoleChange(store,plan,'demo-shca-rules',stamp);
  await assert.rejects(finalizeRoleChange(path,'pending',stamp,'auth-update'));
});
