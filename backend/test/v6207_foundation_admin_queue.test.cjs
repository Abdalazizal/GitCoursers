'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_foundation_admin_logic.cjs');
const T='SHCA-'+'a'.repeat(32),U='SHCA-'+'b'.repeat(32),V='SHCA-'+'c'.repeat(32);
const base={role:'admin',targetUid:'u9',reason:'Institutional promotion request',createdAtMs:100,expiresAtMs:5000};
test('queue keeps pending and approved unexpired tickets, newest first',()=>{
  const rows=[{...base,ticket:T,status:'pending',requestedBy:'root1'},
    {...base,ticket:U,status:'approved',requestedBy:'root1',approvedBy:'root2',createdAtMs:200},
    {...base,ticket:V,status:'consumed',requestedBy:'root1'},
    {...base,ticket:'SHCA-'+'d'.repeat(32),status:'pending',requestedBy:'root1',expiresAtMs:999}];
  const q=L.approvalQueue(rows,{actorUid:'root2',nowMs:1000});
  assert.deepEqual(q.map(r=>r.ticket),[U,T]);
});
test('the requester cannot approve; only the approver can execute',()=>{
  const rows=[{...base,ticket:T,status:'pending',requestedBy:'root1'},
    {...base,ticket:U,status:'approved',requestedBy:'root1',approvedBy:'root2'}];
  const asRequester=L.approvalQueue(rows,{actorUid:'root1',nowMs:1000});
  assert.equal(asRequester.find(r=>r.ticket===T).canApprove,false);
  assert.equal(asRequester.find(r=>r.ticket===U).canExecute,false);
  const asSecond=L.approvalQueue(rows,{actorUid:'root2',nowMs:1000});
  assert.equal(asSecond.find(r=>r.ticket===T).canApprove,true);
  assert.equal(asSecond.find(r=>r.ticket===U).canExecute,true);
});
test('malformed rows are dropped, never trusted',()=>{
  assert.deepEqual(L.approvalQueue([{...base,ticket:'SHCA-x',status:'pending'},null,{...base,ticket:T,status:'pending',role:'teacher'}],{actorUid:'r',nowMs:1}),[]);
  assert.throws(()=>L.approvalQueue('x'));
});
