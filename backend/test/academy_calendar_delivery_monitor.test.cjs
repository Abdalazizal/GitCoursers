'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const M=require('../functions/academy_calendar_delivery_monitor.cjs');
const F=require('../functions/academy_learning_inbox_filters.cjs');
const inst='school_01',auth={uid:'root_user',token:{platformRoot:true,email_verified:true}};
const now=new Date('2026-11-26T08:00:00Z');
class Query{constructor(rows){this.rows=rows;}where(k,op,v){return new Query(this.rows.filter(row=>op==='=='?row[k]===v:row[k]<=v));}count(){return{get:async()=>({data:()=>({count:this.rows.length})})};}}
function fixture(){const notices=[{recipientUid:'student_1',status:'unread',eventType:'calendarReminder'},{recipientUid:'student_1',status:'read',eventType:'approveCourse'},{recipientUid:'other',status:'unread',eventType:'calendarReminder'}];const jobs=[{institutionId:inst,status:'queued',dueAt:now},{institutionId:inst,status:'sending',leaseAt:new Date(now-600000)},{institutionId:inst,status:'unexpected'},{institutionId:'other_inst',status:'sent'}];const root={collection:()=>new Query(notices)};return{root,db:{collection:n=>n==='institutions'?{doc:i=>{assert.equal(i,inst);return root;}}:new Query(jobs)}};}
test('monitor aggregates only the requested institution and classifies unknown records',async()=>{const {db}=fixture();const r=await M.monitor({db,auth,input:{institutionId:inst},now});assert.equal(r.total,3);assert.equal(r.states.sent,0);assert.equal(r.due,1);assert.equal(r.expiredLease,1);assert.equal(r.unclassified,1);assert.equal(r.internalNotices,2);assert.equal(JSON.stringify(r).includes('student_1'),false);});
test('monitor refuses a non-root caller',async()=>{await assert.rejects(M.monitor({db:fixture().db,auth:{uid:'student_1',token:{}},input:{institutionId:inst},now}));});
test('private counts distinguish read and unread and scope to owner',async()=>{const {root}=fixture();const r=await F.counts({root,uid:'student_1',input:{institutionId:inst,action:'counts'}});assert.deepEqual([r.total,r.unread,r.read,r.consistent],[2,1,1,true]);});
