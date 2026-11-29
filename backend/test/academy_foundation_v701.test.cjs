'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_foundation_operations_logic.cjs');
test('settings restore inspection never requires an Auth UID',()=>{
 assert.deepEqual(L.inspectionPlan({kind:'settings_restore',snapshotId:'abc'}),{source:'settings',snapshotId:'abc'});
 assert.throws(()=>L.inspectionPlan({kind:'settings_restore'}),/invalid_operation_record/);
});
test('role and disabled inspections enforce typed expectations',()=>{
 assert.deepEqual(L.inspectionPlan({kind:'role',targetUid:'u1',requestedRole:'teacher'}).expected,{role:'teacher'});
 assert.deepEqual(L.inspectionPlan({kind:'account',targetUid:'u1',requestedDisabled:false}).expected,{disabled:false});
 assert.throws(()=>L.inspectionPlan({kind:'account',targetUid:'u1',requestedDisabled:'false'}));
 assert.throws(()=>L.inspectionPlan({kind:'unexpected',targetUid:'u1'}));
});
test('inspection requires completed journal and matching external state',()=>{
 assert.deepEqual(L.compareInspection({role:'teacher'},{role:'teacher'},'completed'),{matches:true,requiresReview:false});
 assert.deepEqual(L.compareInspection({role:'teacher'},{role:'student'},'completed'),{matches:false,requiresReview:true});
 assert.deepEqual(L.compareInspection({disabled:false},{disabled:false},'pending'),{matches:true,requiresReview:true});
});
