'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_calendar_sync_logic.cjs');
const event={key:'12345',start:'2026-11-21T06:00:00Z',end:'2026-11-21T07:00:00Z',title:'درس',description:'مراجعة',location:'قاعة'};
test('UTC conversion of Asia/Aden keeps seconds',()=>{
  assert.equal(L.exactUtc('2026-11-21',9*3600+33,'Asia/Aden'),'2026-11-21T06:00:33Z');
  assert.equal(L.exactUtc('2026-11-21',86400,'Asia/Aden'),'2026-11-21T21:00:00Z');
});
test('nonexistent DST local time fails closed',()=>{
  assert.throws(()=>L.exactUtc('2026-03-08',2*3600+30*60,'America/New_York'),/nonexistent/);
});
test('ambiguous DST local time fails closed',()=>{
  assert.throws(()=>L.exactUtc('2026-11-01',1*3600+30*60,'America/New_York'),/ambiguous/);
});
test('regular New York time accounts for seasonal timezone offsets',()=>{
  assert.equal(L.exactUtc('2026-01-19',9*3600,'America/New_York'),'2026-01-19T14:00:00Z');
  assert.equal(L.exactUtc('2026-07-20',9*3600,'America/New_York'),'2026-07-20T13:00:00Z');
});
test('invalid timestamps and timezone are rejected',()=>{
  assert.throws(()=>L.exactUtc('2026-02-30',120,'UTC'),/date_invalid/);
  assert.throws(()=>L.exactUtc('2026-11-21',-1,'UTC'),/time_invalid/);
  assert.throws(()=>L.exactUtc('2026-11-21',200,'Moon/Crater'),/timezone_invalid/);
});
test('unique stable calendar identities scope events',()=>{
  const a=L.eventKey('course_1','week_1','2026-11-21','slot_1');
  assert.equal(a,L.eventKey('course_1','week_1','2026-11-21','slot_1'));
  assert.notEqual(a,L.eventKey('course_2','week_1','2026-11-21','slot_1'));
});
test('recurrence overrides closed days and exports distinct event instances',()=>{
  const plan={mode:'published',timezone:'Asia/Aden',days:Array.from({length:7},(_,i)=>({day:i,enabled:true,slots:i===0?[{id:'slot_a',visible:true,title:'A',startSecond:32401,endSecond:36003}]:[]})),
    exceptions:[{date:'2026-11-23',day:0,closed:true,slots:[],reason:'عطلة'}]};
  const week={mode:'published',startOn:'2026-11-23',endOn:'2026-11-30'};
  assert.equal(L.occurrences(plan,week,'course','week').length,0);
  plan.exceptions=[];
  const rows=L.occurrences(plan,week,'course','week');assert.equal(rows.length,1);
  assert.equal(rows[0].start,'2026-11-23T06:00:01Z');
});
test('provider payloads have UTC dates and stable metadata',()=>{
  assert.equal(L.expectedEvent('google',event).extendedProperties.private.shcaKey,'12345');
  assert.match(L.expectedEvent('google',event).id,/^[a-v0-9]{5,1024}$/);
  assert.equal(L.expectedEvent('microsoft',event).transactionId,'shca12345');
});
test('remote edited or removed events never silently overwrite academic plan',()=>{
  const remote={...event,version:'v1',deleted:false};
  const fp=L.remoteFingerprint(event);
  assert.equal(L.classify(event,remote,fp),'in_sync');
  assert.equal(L.classify(event,{...remote,title:'Updated'},fp),'remote_modified_requires_review');
  assert.equal(L.classify({...event,title:'Local change'}, {...remote,title:'External change'},fp),'conflict_both_modified');
  assert.equal(L.classify(event,{...remote,deleted:true},fp),'remote_deleted_requires_review');
});
