'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const {validate,documentId,runPlayback}=require('../functions/academy_learning_hall_playback_transaction.cjs');
const sha='a'.repeat(64);
const base={institutionId:'school',cohortId:'cohort',lessonId:'lesson',assetSha256:sha};
const cp={studentId:'student',lessonId:'lesson',assetSha256:sha,positionMs:100,durationMs:1000,updatedAtMs:1000,revision:0,completed:false};
function harness(){let stored=null;let writes=0;
 const db={collection:()=>({doc:id=>({id,collection:name=>({doc:key=>({id:key})})})}),runTransaction:async fn=>fn({get:async()=>({exists:!!stored,data:()=>stored}),set:(ref,row)=>{stored=row;writes++}})};
 const auth={uid:'student',token:{role:'student',institutionId:'school',email_verified:true}};
 const authorize=async()=>({proof:{enrollmentRecordId:'enrollment'},sourceVersion:'source-v1',policy:{settings:{}}});
 return {db,auth,authorize,read:()=>stored,writes:()=>writes};}
test('strict request validation',()=>{assert.throws(()=>validate({...base,action:'save',checkpoint:cp,admin:true}));assert.throws(()=>validate({...base,action:'read',checkpoint:cp}));assert.throws(()=>validate({...base,action:'save',checkpoint:{...cp,positionMs:-1}}));});
test('stable opaque document id',()=>{assert.equal(documentId('student',base),documentId('student',base));assert.notEqual(documentId('other',base),documentId('student',base));});
test('checkpoint save, read, conflict and completion monotonicity',async()=>{
 const h=harness(),opts={db:h.db,auth:h.auth,authorize:h.authorize,now:()=>2000};
 const first=await runPlayback({...opts,input:{...base,action:'save',checkpoint:cp}});
 assert.equal(first.checkpoint.revision,1);
 const read=await runPlayback({...opts,input:{...base,action:'read'}});assert.equal(read.checkpoint.positionMs,100);
 const conflict=await runPlayback({...opts,input:{...base,action:'save',checkpoint:cp}});
 assert.equal(conflict.conflict,true);assert.equal(h.writes(),1);
 const next=await runPlayback({...opts,input:{...base,action:'save',checkpoint:{...cp,revision:1,completed:true}}});
 assert.equal(next.checkpoint.completed,true);
 const later=await runPlayback({...opts,input:{...base,action:'save',checkpoint:{...cp,revision:2,completed:false}}});
 assert.equal(later.checkpoint.completed,true);
});
test('rejects mismatched student, asset and missing authorization',async()=>{
 const h=harness(),opts={db:h.db,auth:h.auth,authorize:h.authorize,now:()=>2000};
 await assert.rejects(runPlayback({...opts,input:{...base,action:'save',checkpoint:{...cp,studentId:'other'}}}),/checkpoint_forbidden/);
 await assert.rejects(runPlayback({...opts,input:{...base,action:'save',checkpoint:{...cp,assetSha256:'b'.repeat(64)}}}),/playback_identity_mismatch/);
 await assert.rejects(runPlayback({...opts,authorize:async()=>{throw Error('enrollment_required')},input:{...base,action:'read'}}),/enrollment_required/);
});
test('fails closed when lesson changes or enrollment changes',async()=>{
 const h=harness(),opts={db:h.db,auth:h.auth,authorize:h.authorize,now:()=>2000};
 await runPlayback({...opts,input:{...base,action:'save',checkpoint:cp}});
 await assert.rejects(runPlayback({...opts,authorize:async()=>({proof:{enrollmentRecordId:'new'},sourceVersion:'source-v1'}),input:{...base,action:'read'}}),/playback_source_or_enrollment_changed/);
});
