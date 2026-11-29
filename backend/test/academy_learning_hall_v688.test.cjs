'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const E=require('../functions/academy_learning_hall_offline_entitlement.cjs');
const input={institutionId:'school001',cohortId:'cohort1',lessonId:'lesson1',action:'issue',requestedSeconds:3600};
const asset={lessonId:'lesson1',assetId:'asset1',status:'published',offlineEnabled:true,sha256:'a'.repeat(64),sizeBytes:1234,downloadUrl:'https://cdn.example.org/lesson.mp4'};
const auth={uid:'student1',token:{institutionId:'school001',role:'student',email_verified:true}};
function fixture(record=asset){
 const writes=[];const refs={};
 const root={id:'school001',collection(name){return {doc(id){const key=name+'/'+id;return refs[key]??={key};}}}};
 const db={collection(){return {doc(){return root;}}},async runTransaction(callback){return callback({async get(ref){return ref.key.startsWith('academy_learning_hall_offline_assets/')?{exists:!!record,data:()=>record}:{exists:false};},set(ref,row){writes.push([ref,row]);}})}};
 return {db,writes};
}
const authorize=async()=>({proof:{enrollmentRecordId:'enroll1'},sourceVersion:'v1',policy:{settings:{mediaEnabled:true,offlineEnabled:true}}});
test('offline request rejects client-controlled URL and digest',()=>{assert.throws(()=>E.validate({...input,downloadUrl:'https://evil.example'}));assert.throws(()=>E.validate({...input,assetSha256:'a'.repeat(64)}));});
test('rejects invalid duration and status mutation',()=>{assert.throws(()=>E.validate({...input,requestedSeconds:86401}));assert.throws(()=>E.validate({...input,action:'status'}));});
test('trusted asset enforces published HTTPS and size',()=>{for(const changes of [{downloadUrl:'http://cdn.example.org/x'},{status:'draft'},{sizeBytes:0},{downloadUrl:'https://127.0.0.1/x'},{offlineEnabled:false}])assert.throws(()=>E.trustedAsset({...asset,...changes},'lesson1'));});
test('issue returns server catalog and writes scoped lease',async()=>{const f=fixture();const result=await E.runEntitlement({db:f.db,auth,input,authorize,now:()=>100000});assert.equal(result.downloadUrl,asset.downloadUrl);assert.equal(result.expiresAtMs,3700000);assert.equal(f.writes.length,1);assert.equal(f.writes[0][1].ownerUid,'student1');});
test('status returns inactive for missing lease',async()=>{const f=fixture();const result=await E.runEntitlement({db:f.db,auth,input:{institutionId:'school001',cohortId:'cohort1',lessonId:'lesson1',action:'status'},authorize,now:()=>100000});assert.equal(result.active,false);assert.equal(f.writes.length,0);});
test('deny if policy disables offline',async()=>{const f=fixture();await assert.rejects(E.runEntitlement({db:f.db,auth,input,authorize:async()=>({proof:{enrollmentRecordId:'enroll1'},sourceVersion:'v1',policy:{settings:{offlineEnabled:false}}})}),/offline_disabled/);assert.equal(f.writes.length,0);});
test('deny missing catalog media',async()=>{const f=fixture(null);await assert.rejects(E.runEntitlement({db:f.db,auth,input,authorize}),/offline_asset_not_available/);});
test('deny nonstudent',async()=>{const f=fixture();await assert.rejects(E.runEntitlement({db:f.db,auth:{...auth,token:{...auth.token,role:'teacher'}},input,authorize}),/permission_denied/);});
