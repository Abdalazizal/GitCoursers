'use strict';
const {test}=require('node:test'),A=require('node:assert/strict'),G=require('../functions/knowledge_private_callable_guard.cjs');
test('private guard denies anonymous or unverified claims before verifier',async()=>{for(const auth of [null,{uid:'x',token:{}},{uid:'x',token:{email_verified:false}}]){let called=false;await A.rejects(G.guard(auth,async()=>{called=true;})(),/denied/);A.equal(called,false);}});
test('private guard rejects revoked live identity after reading',async()=>{let count=0;const guard=G.guard({uid:'x',token:{email_verified:true}},async()=>{if(++count===2)throw Error('revoked');});await A.rejects(G.withGuard(guard,async()=>({private:'data'})),/denied/);});
test('private guard returns result only when both checks succeed',async()=>{let count=0;const guard=G.guard({uid:'x',token:{email_verified:true}},async()=>{count++;});A.equal(await G.withGuard(guard,async()=>42),42);A.equal(count,2);});
