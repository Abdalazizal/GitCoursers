'use strict';const {test}=require('node:test'),A=require('node:assert/strict'),C=require('../functions/institution_readiness/contract.cjs');
test('scope rejects cross institution, traversal, and reserved ids',()=>{for(const id of ['../foo','__abc__','/abc',''])A.throws(()=>C.id(id));A.throws(()=>C.scope({institutionId:'school_2',revision:1},'school_1'));});
test('invalid lists and revisions fail closed',()=>{A.throws(()=>C.list(['x','x']));A.throws(()=>C.list(['x'],0));for(const v of [0,1.1,NaN,Infinity])A.throws(()=>C.revision(v));});
