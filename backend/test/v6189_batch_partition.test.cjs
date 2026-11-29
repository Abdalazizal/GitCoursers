'use strict';const {test}=require('node:test'),A=require('node:assert/strict'),F=require('./helpers/batch_rehearsal_fixture.cjs');
const {partition}=require('../scripts/institution-rehearsal-batch/partition.cjs');
test('byte limit splits large rows and never drops rows',()=>{const rows=Array.from({length:9},(_,i)=>({id:i,value:'x'.repeat(600000)}));const b=partition(rows);A.equal(b.length,3);A.deepEqual(b.flat(),rows);A.ok(b.every(x=>x.reduce((n,r)=>n+Buffer.byteLength(JSON.stringify(r)),0)<=2*1024*1024));});
test('rejects a row that cannot fit and permits empty partition',()=>{A.throws(()=>partition([{v:'x'.repeat(2*1024*1024)}]),/limit/);A.deepEqual(partition([]),[]);});
