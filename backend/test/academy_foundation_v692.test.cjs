'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_foundation_admin_logic.cjs');
const root={uid:'root1',token:{email_verified:true,platformRoot:true}};
test('approval request validates target and justification',()=>{
 assert.equal(L.validateApprovalRequest({uid:'u2',role:'admin',reason:'Institutional promotion request'},root).uid,'u2');
 assert.throws(()=>L.validateApprovalRequest({uid:'root1',role:'admin',reason:'Institutional promotion request'},root));
 assert.throws(()=>L.validateApprovalRequest({uid:'u2',role:'admin',reason:'short'},root));
});
test('approval must be independent, approved, target-bound and not expired',()=>{
 const record={status:'approved',targetUid:'u2',role:'admin',requestedBy:'root1',approvedBy:'root2',expiresAtMs:2000};
 assert.equal(L.assertApproval(record,{actorUid:'root2',targetUid:'u2',nowMs:1000}),true);
 assert.throws(()=>L.assertApproval({...record,approvedBy:'root1'},{actorUid:'root1',targetUid:'u2',nowMs:1000}));
 assert.throws(()=>L.assertApproval(record,{actorUid:'root2',targetUid:'u3',nowMs:1000}));
 assert.throws(()=>L.assertApproval(record,{actorUid:'root2',targetUid:'u2',nowMs:2000}));
 assert.throws(()=>L.assertApproval({...record,status:'consumed'},{actorUid:'root2',targetUid:'u2',nowMs:1000}));
});
test('audit pagination input is bounded',()=>{
 assert.deepEqual(L.validateAuditPage({limit:500}),{limit:100,cursor:null});
 assert.deepEqual(L.validateAuditPage({limit:10,cursor:'abc123'}),{limit:10,cursor:'abc123'});
 assert.throws(()=>L.validateAuditPage({cursor:'bad/path'}));
});
