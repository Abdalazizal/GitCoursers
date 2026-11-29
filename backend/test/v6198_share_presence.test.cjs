'use strict';
const {test}=require('node:test'),a=require('node:assert/strict'),{database}=require('./helpers/administrative_registry_db.cjs');
const L=require('../functions/knowledge_collaboration_logic.cjs'),P=require('../functions/knowledge_share_presence/transaction.cjs');
const path='knowledge_collaboration/s';
function fixture(patch={}){const f=database({[path]:{...L.create({recipient:'b',role:'edit',title:'t',markdown:'base'},'a'),...patch}});return {...f,pulse:(uid='a',mode='viewing',now=100000,extra={})=>P.pulse({db:f.db,ref:f.db.collection('knowledge_collaboration').doc('s'),uid,data:{id:'s',mode},clock:()=>now,authorize:async()=>{},...extra})};}
test('pulse exposes only peer role and short-lived mode',async()=>{const f=fixture();a.deepEqual((await f.pulse()).peer,{role:'recipient',active:false});const r=await f.pulse('b','editing',100100);a.deepEqual(r.peer,{role:'owner',active:true,mode:'viewing',remainingMs:44900});a.deepEqual(Object.keys(f.rows.get(path+'/presence/recipient')).sort(),['mode','role','schema','seenAtMs','uid']);a.equal(f.rows.get(path).revision,1);});
test('peer expires and future timestamps are not active',async()=>{const f=fixture();await f.pulse();a.equal((await f.pulse('b','viewing',145000)).peer.active,false);a.equal((await f.pulse('b','viewing',99999)).peer.active,false);});
test('nonparticipant and revoked share denied',async()=>{await a.rejects(fixture().pulse('other'),/denied/);await a.rejects(fixture({revoked:true}).pulse(),/denied/);});
test('read-only participant can view but cannot signal editing',async()=>{const f=fixture({role:'read'});await f.pulse('b');await a.rejects(f.pulse('b','editing'),/denied/);});
test('downgraded peer state is masked as viewing',async()=>{const f=fixture();await f.pulse('b','editing');f.rows.set(path,{...f.rows.get(path),role:'read'});a.equal((await f.pulse()).peer.mode,'viewing');});
test('repeated heartbeat uses two fixed records',async()=>{const f=fixture();for(let n=0;n<5;n++){await f.pulse('a','viewing',100000+n);await f.pulse('b','editing',100000+n);}a.equal(f.rows.size,3);});
test('unexpected fields and modes rejected',async()=>{const f=fixture();await a.rejects(f.pulse('a','bad'),/invalid/);await a.rejects(f.pulse('a','viewing',100000,{data:{id:'s',mode:'viewing',text:'secret'}}),/invalid/);});
test('live auth and transaction failure do not record activity',async()=>{const f=fixture();await a.rejects(f.pulse('a','viewing',100000,{authorize:async()=>{throw Error('denied');}}),/denied/);f.abort();await a.rejects(f.pulse(),/abort/);a.equal(f.rows.size,1);});
