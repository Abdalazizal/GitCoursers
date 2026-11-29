'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_foundation_operations_logic.cjs');
const root={uid:'root1',token:{email_verified:true,platformRoot:true}};
test('release governance enforces bounded semantic version and build',()=>{
 assert.equal(L.validateRelease({channel:'stable',version:'6.93.0+299',minBuild:299},root).minBuild,299);
 assert.throws(()=>L.validateRelease({channel:'stable',version:'latest',minBuild:1},root));
 assert.throws(()=>L.validateRelease({channel:'stable',version:'6.93.0',minBuild:-1},root));
});
test('integration configuration rejects private addresses and secrets',()=>{
 assert.equal(L.validateIntegration({service:'calendar',enabled:true,endpoint:'https://api.example.com/v1'},root).service,'calendar');
 assert.throws(()=>L.validateIntegration({service:'calendar',enabled:true,endpoint:'http://example.com'},root));
 assert.throws(()=>L.validateIntegration({service:'calendar',enabled:true,endpoint:'https://127.0.0.1/'},root));
 assert.throws(()=>L.validateIntegration({service:'calendar',enabled:true,endpoint:'https://api.example.com/?token=secret'},root));
});
test('operations pagination and inspection id validation',()=>{
 assert.deepEqual(L.validatePage({limit:50}),{limit:50,cursor:null});
 assert.throws(()=>L.validatePage({limit:101}));
 assert.equal(L.validateOperation({operationId:'a'.repeat(32)},root),'a'.repeat(32));
 assert.throws(()=>L.validateOperation({operationId:'../etc'},root));
});
