'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_foundation_selfservice_logic.cjs');
const auth={uid:'student_1'};
test('account export requires authentication',()=>assert.throws(()=>L.validateEmpty({},null)));
test('account export rejects injected uid',()=>assert.throws(()=>L.validateEmpty({uid:'other'},auth)));
test('account export only permits empty request',()=>assert.equal(L.validateEmpty({},auth),'student_1'));
test('audit pagination defaults and binds user',()=>assert.deepEqual(L.validatePage({},auth),{uid:'student_1',limit:25,cursor:null}));
test('audit rejects unbounded limit',()=>assert.throws(()=>L.validatePage({limit:1000},auth)));
test('audit rejects injected uid',()=>assert.throws(()=>L.validatePage({uid:'other'},auth)));
test('audit rejects invalid cursor',()=>assert.throws(()=>L.validatePage({cursor:'../escape'},auth)));
test('audit accepts safe cursor',()=>assert.equal(L.validatePage({limit:50,cursor:'abc_123'},auth).cursor,'abc_123'));
test('export does not leak password, claims or tokens',()=>{
 const result=L.safeAccountExport({uid:'u',email:'a@b.test',passwordHash:'secret',customClaims:{platformRoot:true},metadata:{}},{productAnalytics:true,profileDiscoverable:false});
 assert.equal(result.privacy.productAnalytics,true);assert.equal(JSON.stringify(result).includes('secret'),false);assert.equal(JSON.stringify(result).includes('platformRoot'),false);
});
test('audit output is limited to action and timestamp',()=>{
 const event=L.sanitizeAudit({id:'x',data:()=>({action:'login',target:'u',secret:'hidden'})});
 assert.deepEqual(event,{id:'x',action:'login',createdAt:null});
});
