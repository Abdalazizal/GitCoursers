'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const {runRetentionService}=require('../functions/academy_learning_hall_retention_service.cjs');
const policy={institutionId:'school',category:'private_journal',status:'active',approvedByUid:'secondAdmin',approvalReference:'approval1',retentionDays:30,legalHold:false,deleteAfterExpiry:true,policyVersion:2};
const input={institutionId:'school',category:'private_journal',mode:'dry_run',limit:10};
function setup(row=policy){let calls=0;return {db:{collection:()=>({doc:()=>({collection:()=>({doc:()=>({get:async()=>({exists:!!row,data:()=>row})})})})})},adapterFactory:()=>({listCandidates:async()=>{calls++;return []},readCurrent:async()=>null,appendAudit:async()=>({id:'a'}),deleteIfVersion:async()=>true}),calls:()=>calls};}
const auth={uid:'admin1',token:{institutionId:'school',role:'admin',email_verified:true}};
test('admin preview uses only approved server policy',async()=>{const s=setup();const result=await runRetentionService({...s,auth,input,nowMs:1000});assert.equal(result.examined,0);assert.equal(result.mode,'dry_run');assert.equal(s.calls(),1)});
test('missing policy fails closed',async()=>{const s=setup(null);await assert.rejects(runRetentionService({...s,auth,input}),/not_configured/)});
test('unapproved policy fails closed',async()=>{const s=setup({...policy,approvalReference:''});await assert.rejects(runRetentionService({...s,auth,input}),/not_approved/)});
test('student denied before data reads',async()=>{const s=setup();await assert.rejects(runRetentionService({...s,auth:{uid:'student',token:{institutionId:'school',role:'student',email_verified:true}},input}),/permission_denied/);assert.equal(s.calls(),0)});
test('execute requires independently recorded approval',async()=>{const s=setup();await assert.rejects(runRetentionService({...s,auth,input:{...input,mode:'execute'}}),/approval_required/)});
test('unsupported categories denied',async()=>{const s=setup();await assert.rejects(runRetentionService({...s,auth,input:{...input,category:'caption_track'}}),/not_supported/)});
test('global hold prevents execute',async()=>{const s=setup({...policy,legalHold:true});await assert.rejects(runRetentionService({...s,auth,input:{...input,mode:'execute',approvalId:'approval2'}}),/deletion_disabled/)});
