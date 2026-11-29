'use strict';const {test}=require('node:test'),A=require('node:assert/strict'),F=require('./helpers/batch_rehearsal_fixture.cjs');
const H=require('../scripts/institution-rehearsal-batch/checkpoint.cjs');
test('checkpoint enforces status, batch range and all identities',()=>{const a=F.args(),p=F.build(a.m,a.inst,a.types).report,h=H.header(p,a.target);A.deepEqual(H.parse(h,p,a.target),h);for(const patch of [{completed:-1},{completed:4},{status:'verified'},{status:'unknown'},{targetProject:'other'},{extra:1}])A.throws(()=>H.parse({...h,...patch},p,a.target),/conflict/);});
