'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const OA=require('../functions/academy_calendar_oauth.cjs');
const T=require('../functions/academy_daily_schedule_transaction.cjs');
const Sync=require('../functions/academy_calendar_sync_transaction.cjs');
const CAL=require('../functions/academy_calendar_sync_logic.cjs');
const env={SHCA_CALENDAR_CIPHER_KEY:'a'.repeat(64),
  SHCA_GOOGLE_CLIENT_ID:'client',SHCA_GOOGLE_CLIENT_SECRET:'secret',
  SHCA_CALENDAR_CALLBACK_URL:'https://example.com/calendar-callback'};
const inst='academy_inst',uid='staff_uid',auth={uid,token:{institutionId:inst,role:'teacher',email_verified:true}};
const week={mode:'published',startOn:'2026-11-23',endOn:'2026-11-30',lessonIds:[]};
const time={startSecond:32400,endSecond:36000,visible:true,id:'slot_1',title:'الحصة الأولى',
  description:'مراجعة',location:'القاعة',reminderBeforeSeconds:300,
  type:'review',track:'main',lessonId:'',color:'navy',points:0};
const plan={mode:'published',timezone:'Asia/Aden',title:'الجدول المعتمد',notes:'',days:Array.from({length:7},(_,day)=>({
  day,enabled:true,title:'يوم',notes:'',slots:day===0?[{...time}]:[]})),exceptions:[]};
class Query{
  constructor(db,path,conditions=[],n=Infinity){Object.assign(this,{db,path,conditions,n});}
  where(k,op,v){return new Query(this.db,this.path,[...this.conditions,[k,v]],this.n);}
  limit(n){return new Query(this.db,this.path,this.conditions,n);}
  async get(){const docs=[...this.db.items.entries()].filter(([p,row])=>p.startsWith(this.path+'/')&&
    !p.slice(this.path.length+1).includes('/')&&this.conditions.every(([k,v])=>row[k]===v))
    .slice(0,this.n).map(([p,row])=>({id:p.split('/').at(-1),data:()=>structuredClone(row),
      ref:this.db.doc(p)}));return {docs,size:docs.length};}
}
class Fake{
  constructor(){this.items=new Map();this.next=0;}
  doc(path){return {id:path.split('/').at(-1),path,db:this,
    get:async()=>({exists:this.items.has(path),data:()=>structuredClone(this.items.get(path))}),
    set:async row=>this.items.set(path,structuredClone(row)),
    create:async row=>{if(this.items.has(path))throw Error('exists');this.items.set(path,structuredClone(row));},
    update:async row=>{if(!this.items.has(path))throw Error('missing');this.items.set(path,{...this.items.get(path),...structuredClone(row)});},
    delete:async()=>this.items.delete(path),
    collection:name=>this.collection(path+'/'+name)};}
  collection(path){return {doc:id=>this.doc(path+'/'+(id||'auto_'+(++this.next))),
    where:(k,op,v)=>new Query(this,path).where(k,op,v)};}
  async runTransaction(fn){return fn({});}
  connect(){const id=Sync.encryptedId(inst,uid,'google');const ref=this.doc(`institutions/${inst}/academy_calendar_connections/${id}`);
    this.items.set(ref.path,{institutionId:inst,ownerUid:uid,provider:'google',status:'connected',
      cipher:OA.encrypt({accessToken:'very-long-access-token',refreshToken:'some-refresh',
        expiresAt:Date.now()+3600000},env)});}
}
const originalList=T.list,originalWeek=T.validWeek;
let currentPlan=structuredClone(plan),revision=1;
T.list=async()=>({plan:structuredClone(currentPlan),scheduleRevision:revision,
  weekRevision:1,needsReview:false});
T.validWeek=async()=>({week,revision:1});
const base={institutionId:inst,courseId:'course_1',weekId:'week_1',provider:'google'};
async function call(db,read,create,modify){return Sync.sync({db,auth,env,input:{...base},
  read,create,modify,now:Date.now()});}
test('first outbound sync creates exactly one managed external event and durable mapping',async()=>{
  const db=new Fake();db.connect();revision=1;currentPlan=structuredClone(plan);
  let created=0;const create=async()=>{created++;return {id:'remote1',version:'"v1"'};};
  const state=await call(db,async()=>{},create,async()=>{});
  assert.equal(state.summary.created,1);assert.equal(created,1);
  const links=[...db.items.values()].filter(r=>r.remoteId==='remote1');assert.equal(links.length,1);
  assert.equal(links[0].state,'synced');
});
test('remote edits create a review item; local approved plan never changes implicitly',async()=>{
  const db=new Fake();db.connect();revision=1;currentPlan=structuredClone(plan);
  await call(db,async()=>{},async()=>({id:'remote1',version:'"v1"'}),async()=>{});
  const current=CAL.occurrences(plan,week,'course_1','week_1')[0];
  const remote={id:'remote1',etag:'"v2"',summary:'changed externally',
    start:{dateTime:current.start},end:{dateTime:current.end},description:current.description,location:current.location};
  let modified=0;const state=await call(db,async()=>remote,async()=>{throw Error('never');},async()=>{modified++;});
  assert.equal(state.summary.remoteChanges,1);assert.equal(modified,0);
  const inbox=await Sync.reviews({db,input:base,auth});
  assert.equal(inbox.items.length,1);
  assert.equal(inbox.items[0].reason,'remote_modified_requires_review');
  assert.equal(currentPlan.days[0].slots[0].title,'الحصة الأولى');
});
test('outbound approved change uses optimistic version rather than unconditional remote overwrite',async()=>{
  const db=new Fake();db.connect();revision=1;currentPlan=structuredClone(plan);
  await call(db,async()=>{},async()=>({id:'remote1',version:'"v1"'}),async()=>{});
  revision=2;currentPlan.days[0].slots[0].title='عنوان جديد';
  const baseEvent=CAL.occurrences(plan,week,'course_1','week_1')[0];
  const remote={id:'remote1',etag:'"v1"',summary:baseEvent.title,
    start:{dateTime:baseEvent.start},end:{dateTime:baseEvent.end},
    description:baseEvent.description,location:baseEvent.location};
  let receivedEtag;
  const out=await call(db,async()=>remote,async()=>{},async(s,t,id,event,etag)=>{
    receivedEtag=etag;return{id,version:'"v2"'};});
  assert.equal(receivedEtag,'"v1"');assert.equal(out.summary.updated,1);
});
test('explicit keep-academic resolution patches only after rechecking external version',async()=>{
  const db=new Fake();db.connect();revision=1;currentPlan=structuredClone(plan);
  await call(db,async()=>{},async()=>({id:'remote1',version:'"v1"'}),async()=>{});
  const item=CAL.occurrences(plan,week,'course_1','week_1')[0];
  const remote={id:'remote1',etag:'"v2"',summary:'External edit',
    start:{dateTime:item.start},end:{dateTime:item.end},description:item.description,location:item.location};
  await call(db,async()=>remote,async()=>{},async()=>{});
  const inbox=await Sync.reviews({db,input:base,auth});
  const reviewId=inbox.items[0].reviewId;
  assert.ok(reviewId);
  let patchEtag;
  const result=await Sync.keepLocal({db,auth,env,input:{...base,reviewId},
    read:async()=>remote,modify:async(s,t,id,v,etag)=>{patchEtag=etag;return{id,version:'"v3"'};}});
  assert.equal(result.status,'synced_academic_schedule_preserved');
  assert.equal(patchEtag,'"v2"');
  assert.equal((await Sync.reviews({db,input:base,auth})).items.length,0);
});
test('external calendar move is transformed to an approved-schedule change REQUEST, not direct write',async()=>{
  const db=new Fake();db.connect();revision=1;currentPlan=structuredClone(plan);
  await call(db,async()=>{},async()=>({id:'remote1',version:'"v1"'}),async()=>{});
  const item=CAL.occurrences(plan,week,'course_1','week_1')[0];
  const remote={id:'remote1',etag:'"v2"',summary:'الدرس المنقول',
    start:{dateTime:'2026-11-23T07:00:00Z'},end:{dateTime:'2026-11-23T08:00:00Z'},
    description:item.description,location:item.location};
  await call(db,async()=>remote,async()=>{},async()=>{});
  const reviewId=(await Sync.reviews({db,input:base,auth})).items[0].reviewId;
  const original=T.propose;let offered;
  T.propose=async args=>{offered=args.input;return{requestId:'request1',status:'submitted'};};
  try{
    const result=await Sync.proposeRemote({db,auth,input:{...base,reviewId}});
    assert.equal(result.status,'pending_independent_academic_approval');
    assert.equal(offered.plan.exceptions[0].slots[0].title,'الدرس المنقول');
    assert.equal(offered.plan.exceptions[0].slots[0].startSecond,36000);
    assert.equal(offered.expectedScheduleRevision,1);
    assert.equal(currentPlan.exceptions.length,0);
  }finally{T.propose=original;}
});
