'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const T=require('../functions/academy_daily_schedule_transaction.cjs');
const P=require('../functions/academy_calendar_push_transaction.cjs');
const L=require('../functions/academy_calendar_push_logic.cjs');
const inst='academy_inst',uid='staff_uid';
const user={uid,token:{institutionId:inst,email_verified:true,role:'teacher'}};
const schedule={mode:'published',timezone:'Asia/Aden',days:Array.from({length:7},(_,day)=>({
  day,enabled:true,slots:day===0?[{id:'slot_1',title:'تدريب',visible:true,
    startSecond:36000,endSecond:39600,reminderBeforeSeconds:900}]:[]})),exceptions:[]};
const week={mode:'published',startOn:'2026-11-23',endOn:'2026-11-30'};
let revision=1;
T.list=async()=>({plan:schedule,needsReview:false,scheduleRevision:revision,weekRevision:1});
T.validWeek=async()=>({week,revision:1});
T.validSchedule=async()=>({plan:schedule,revision,weekRevision:1});
class Query{
  constructor(db,path,filters=[],n=Infinity){Object.assign(this,{db,path,filters,n});}
  where(k,op,v){return new Query(this.db,this.path,[...this.filters,[k,v,op]],this.n);}
  orderBy(){return this;}
  limit(n){return new Query(this.db,this.path,this.filters,n);}
  async get(){const matches=[...this.db.rows.entries()].filter(([path,data])=>
    (this.path.includes('collectionGroup:')?path.split('/').at(-2)===this.path.slice(16):
       path.startsWith(this.path+'/')&&!path.slice(this.path.length+1).includes('/'))&&
    this.filters.every(([key,value,op])=>op==='=='?data[key]===value:
      op==='<='?new Date(data[key]).getTime()<=new Date(value).getTime():false));
    const docs=matches.slice(0,this.n).map(([path,row])=>({id:path.split('/').at(-1),
      ref:this.db.doc(path),data:()=>structuredClone(row)}));
    return {docs,size:docs.length};}
}
class DB{
  constructor(){this.rows=new Map();this.sequence=0;}
  doc(path){return {path,id:path.split('/').at(-1),
    get:async()=>({exists:this.rows.has(path),data:()=>structuredClone(this.rows.get(path))}),
    create:async data=>{if(this.rows.has(path))throw Error('already_exists');this.rows.set(path,structuredClone(data));},
    set:async(data,options)=>{this.rows.set(path,options?.merge?{...this.rows.get(path),...structuredClone(data)}:structuredClone(data));},
    update:async data=>{if(!this.rows.has(path))throw Error('missing');this.rows.set(path,{...this.rows.get(path),...structuredClone(data)});},
    delete:async()=>this.rows.delete(path),collection:name=>this.collection(path+'/'+name)};}
  collection(path){return {doc:id=>this.doc(path+'/'+(id||'auto_'+(++this.sequence))),
    where:(k,op,v)=>new Query(this,path).where(k,op,v)};}
  collectionGroup(name){return {where:(k,op,v)=>new Query(this,'collectionGroup:'+name).where(k,op,v)};}
  batch(){const writes=[];return{create:(ref,row)=>writes.push([ref,row]),commit:async()=>{
    for(const [ref,row] of writes){await ref.create(row);} }};}
  async runTransaction(cb){const tx={get:ref=>ref.get(),update:(ref,row)=>ref.update(row),set:(ref,row)=>ref.set(row),create:(ref,row)=>ref.create(row),delete:ref=>ref.delete()};
    return cb(tx);}
}
const base={institutionId:inst,courseId:'course_1',weekId:'week_1'};
const now=new Date('2026-11-23T06:45:00Z');
test('FCM registration requires user consent and stores token only under server-protected path',async()=>{
  const db=new DB();
  await assert.rejects(P.register({db,input:{...base,deviceId:'browser_1',
    token:'long-valid-token-12345678901234567890',platform:'web',consent:false},auth:user}),/push_consent_required/);
  const registered=await P.register({db,input:{...base,deviceId:'browser_1',
    token:'long-valid-token-12345678901234567890',platform:'web',consent:true},auth:user});
  assert.equal(registered.registered,true);
  assert.equal([...db.rows.values()].filter(r=>r.token).length,1);
});
test('opted-in staff gets idempotent scheduled job; worker sends only when current schedule is valid',async()=>{
  const db=new DB();revision=1;
  await P.register({db,input:{...base,deviceId:'android_1',
    token:'long-valid-token-12345678901234567890',platform:'android',consent:true},auth:user});
  // Pin the subscription clock: real time can be within 24h of the fixture.
  const status=await P.subscribe({db,input:{...base,enabled:true},auth:user,
    now:()=>new Date('2026-11-21T06:00:00Z')});
  assert.equal(status.subscribed,true);
  const first=await P.materialize({db,now:new Date('2026-11-23T06:00:00Z')});
  assert.equal(first.materialized,1);
  const second=await P.materialize({db,now:new Date('2026-11-23T06:00:00Z')});
  assert.equal(second.materialized,0);
  let delivered=0;
  const state=await P.dispatch({db,now,messaging:{sendEachForMulticast:async msg=>{
    delivered++;assert.equal(msg.tokens.length,1);assert.equal(msg.notification.title,'تذكير بموعد أكاديمي');
    return{successCount:1,failureCount:0};}},authApi:{getUser:async()=>({
      disabled:false,emailVerified:true,customClaims:user.token})}});
  assert.equal(delivered,1);assert.equal(state.sent,1);
  const again=await P.dispatch({db,now,messaging:{sendEachForMulticast:async()=>{throw Error('duplicate');}},
    authApi:{getUser:async()=>({emailVerified:true,customClaims:user.token})}});
  assert.equal(again.sent,0);
});
test('opt out works after schedule no longer published and prevents stale delivery',async()=>{
  const db=new DB();revision=1;
  await P.subscribe({db,input:{...base,enabled:true},auth:user});
  await P.materialize({db,now:new Date('2026-11-23T06:00:00Z')});
  revision=2; // original job has revision 1, must not deliver.
  const delivery=await P.dispatch({db,now,messaging:{sendEachForMulticast:async()=>{throw Error('forbidden');}},
    authApi:{getUser:async()=>({emailVerified:true,customClaims:user.token})}});
  assert.equal(delivery.skipped,1);
  const unsubscribed=await P.subscribe({db,input:{...base,enabled:false},auth:user});
  assert.equal(unsubscribed.subscribed,false);
  assert.equal([...db.rows.values()].filter(r=>r.status==='disabled').length,1);
});
test('v6176 device token belongs to only one live binding; old account cannot remove new owner',async()=>{const db=new DB(),token='long-valid-token-12345678901234567890',payload={...base,deviceId:'same_device',token,platform:'android',consent:true};await P.register({db,input:payload,auth:user});const owner2={uid:'staff_other',token:{...user.token,institutionId:'academy_other'}};await P.register({db,input:{...payload,institutionId:'academy_other'},auth:owner2});assert.equal((await P.list({db,input:base,auth:user})).items.length,0);await P.unregister({db,input:payload,auth:user});const page=await P.list({db,input:{institutionId:'academy_other'},auth:owner2});assert.equal(page.items.length,1);assert.equal(page.items[0].active,true);assert.ok(!JSON.stringify(page).includes(token));await P.removeRecord({db,input:{institutionId:'academy_other',recordId:page.items[0].recordId},auth:owner2});assert.equal((await P.list({db,input:{institutionId:'academy_other'},auth:owner2})).items.length,0);});
test('v6176 old device without binding is not used for delivery and may be re-registered',async()=>{const db=new DB(),token='long-valid-token-12345678901234567890';const id=L.deviceId(inst,uid,'old_device');await db.doc(`institutions/${inst}/academy_calendar_push_devices/${id}`).set({institutionId:inst,ownerUid:uid,platform:'android',token,status:'active'});const D=require('../functions/academy_calendar_device_binding.cjs');assert.deepEqual(await D.tokens({db,inst,uid}),[]);assert.equal((await P.list({db,input:base,auth:user})).items[0].active,false);await P.register({db,input:{...base,deviceId:'old_device',platform:'android',token,consent:true},auth:user});assert.deepEqual(await D.tokens({db,inst,uid}),[token]);});
test('v6176 device list is private and other owner cannot remove device record',async()=>{const db=new DB();await P.register({db,input:{...base,deviceId:'private_device',platform:'web',token:'long-valid-token-12345678901234567890',consent:true},auth:user});const r=(await P.list({db,input:base,auth:user})).items[0],other={uid:'other_staff',token:user.token};assert.equal((await P.list({db,input:base,auth:other})).items.length,0);await assert.rejects(P.removeRecord({db,input:{...base,recordId:r.recordId},auth:other}),/integrity/);assert.equal((await P.list({db,input:base,auth:user})).items.length,1);});
test('v6176 stale worker cannot overwrite a reclaimed job',async()=>{const db=new DB(),ref=db.doc('academy_calendar_push_jobs/test_lease');await ref.set({status:'queued',attempts:0,dueAt:now});const first=await P.claim(db,ref,now);assert.ok(first.leaseToken);const later=new Date(now.getTime()+6*60000);await P.recoverExpiredLeases(db,later);const second=await P.claim(db,ref,later);assert.notEqual(first.leaseToken,second.leaseToken);assert.equal(await P.finalize(db,ref,first,{status:'sent'}),false);assert.equal(await P.finalize(db,ref,second,{status:'sent'}),true);assert.equal((await ref.get()).data().status,'sent');});
const Pol176=require('../functions/academy_calendar_push_policy.cjs');
const root176={uid:'platform_root',token:{platformRoot:true,email_verified:true}};
test('v6176 institution policy restricts role and device cap, opt-out remains available',async()=>{const db=new DB();const save=policy=>Pol176.run({db,auth:root176,input:{institutionId:inst,action:'save',policy,reason:'reviewed notification policy'},timestamp:()=>now});await save({...Pol176.DEFAULT,maxDevices:1});const args={db,input:{...base,deviceId:'device_1',platform:'android',token:'long-valid-token-12345678901234567890',consent:true},auth:user};await P.register(args);await assert.rejects(P.register({...args,input:{...args.input,deviceId:'device_2',token:'other-valid-token-12345678901234567890'}}),/device_limit/);await save({...Pol176.DEFAULT,revision:1,allowTeacher:false});await assert.rejects(P.register(args),/disabled/);await assert.rejects(P.subscribe({db,auth:user,input:{...base,enabled:true}}),/disabled/);assert.equal((await Pol176.run({db,auth:user,input:{institutionId:inst,action:'get'},admin:false})).allowed,false);await P.unregister(args);assert.equal((await P.list({db,input:base,auth:user})).items.length,0);assert.equal((await P.subscribe({db,auth:user,input:{...base,enabled:false}})).subscribed,false);});
test('v6176 disabled institution blocks due push without deleting subscription',async()=>{const db=new DB();revision=1;await P.register({db,input:{...base,deviceId:'android_1',token:'long-valid-token-12345678901234567890',platform:'android',consent:true},auth:user});await P.subscribe({db,input:{...base,enabled:true},auth:user,now:()=>new Date('2026-11-21T06:00:00Z')});await P.materialize({db,now:new Date('2026-11-23T06:00:00Z')});await Pol176.run({db,auth:root176,input:{institutionId:inst,action:'save',policy:{...Pol176.DEFAULT,enabled:false},reason:'reviewed notification pause'},timestamp:()=>now});const result=await P.dispatch({db,now,messaging:{sendEachForMulticast:async()=>{throw Error('not allowed');}},authApi:{getUser:async()=>({disabled:false,emailVerified:true,customClaims:user.token})}});assert.equal(result.skipped,1);assert.equal([...db.rows.values()].filter(r=>r.status==='skipped_policy_disabled').length,1);assert.ok([...db.rows.keys()].some(k=>k.includes('academy_calendar_push_subscriptions')));});

test('V6.177 opted-in calendar reminder is durable in app without an FCM device',async()=>{
  const db=new DB();revision=1;await P.subscribe({db,input:{...base,enabled:true},auth:user,now:()=>new Date('2026-11-21T06:00:00Z')});await P.materialize({db,now:new Date('2026-11-23T06:00:00Z')});
  await P.dispatch({db,now,messaging:{sendEachForMulticast:async()=>{throw Error('no device');}},authApi:{getUser:async()=>({disabled:false,emailVerified:true,customClaims:user.token})}});
  const rows=[...db.rows.values()].filter(x=>x.eventType==='calendarReminder');assert.equal(rows.length,1);assert.equal(rows[0].recipientUid,uid);assert.equal(rows[0].cohortId,null);assert.equal(rows[0].status,'unread');
  const root=db.collection('institutions').doc(inst);const verified=await db.runTransaction(tx=>require('../functions/academy_learning_inbox_transaction.cjs').verifiedRow(tx,root,rows[0].notificationId,uid));assert.equal(verified.weekId,'week_1');
  await P.dispatch({db,now,messaging:{sendEachForMulticast:async()=>{throw Error('duplicate');}},authApi:{getUser:async()=>({disabled:false,emailVerified:true,customClaims:user.token})}});assert.equal([...db.rows.values()].filter(x=>x.eventType==='calendarReminder').length,1);
});
test('V6.177 retry after failed push preserves the one audited internal notice',async()=>{
  const db=new DB();revision=1;await P.register({db,input:{...base,deviceId:'android_1',token:'long-valid-token-12345678901234567890',platform:'android',consent:true},auth:user});await P.subscribe({db,input:{...base,enabled:true},auth:user,now:()=>new Date('2026-11-21T06:00:00Z')});await P.materialize({db,now:new Date('2026-11-23T06:00:00Z')});
  const authApi={getUser:async()=>({disabled:false,emailVerified:true,customClaims:user.token})};await P.dispatch({db,now,messaging:{sendEachForMulticast:async()=>({successCount:0,failureCount:1})},authApi});
  await P.dispatch({db,now:new Date(now.getTime()+120000),messaging:{sendEachForMulticast:async()=>({successCount:1,failureCount:0})},authApi});
  assert.equal([...db.rows.values()].filter(x=>x.eventType==='calendarReminder').length,1);assert.equal([...db.rows.values()].filter(x=>x.status==='sent').length,1);
});
