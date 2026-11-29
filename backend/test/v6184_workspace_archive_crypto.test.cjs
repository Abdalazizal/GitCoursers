'use strict';
const {test}=require('node:test'),a=require('node:assert/strict'),E=require('../scripts/workspace-archive-crypto.cjs');
const payload=JSON.stringify({schemaVersion:3,collections:{notes:[{id:'n',title:'آفاق'}]}}),pass='strong-password-123';
test('authenticated encryption preserves original and binds account',()=>{const encrypted=E.encrypt(payload,pass,'a');a.ok(!encrypted.includes('آفاق'));a.equal(E.decrypt(encrypted,pass,'a'),payload);a.throws(()=>E.decrypt(encrypted,pass,'b'),/scope/);});
test('fresh random salts and nonce, wrong password and tamper fail',()=>{const a1=E.encrypt(payload,pass,null),a2=E.encrypt(payload,pass,null);a.notEqual(a1,a2);a.throws(()=>E.decrypt(a1,'another-password',null));const v=JSON.parse(a1);v.tag=Buffer.alloc(16).toString('base64');a.throws(()=>E.decrypt(JSON.stringify(v),pass,null));});
test('malformed envelope and short password rejected',()=>{a.throws(()=>E.decrypt('{}',pass,null));a.throws(()=>E.encrypt(payload,'short',null),/password/);});
