'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_curriculum_import_logic.cjs');
const T=require('../functions/academy_curriculum_import_transaction.cjs');
const inst='school_1',owner={uid:'teacher_1',token:{role:'teacher',institutionId:inst,email_verified:true}},
  reviewer={uid:'admin_2',token:{role:'admin',institutionId:inst,email_verified:true}},
  sameAdmin={uid:'admin_1',token:{role:'admin',institutionId:inst,email_verified:true}},
  outsider={uid:'outsider',token:{role:'admin',institutionId:'different',email_verified:true}};
class Doc {constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}collection(x){return new Col(this.db,`${this.path}/${x}`);}}
class Col {constructor(db,path){this.db=db;this.path=path;}doc(id){return new Doc(this.db,`${this.path}/${id||this.db.auto++}`);}where(){return new Query(this.db,this.path);}}
class Query{constructor(db,path){this.db=db;this.path=path;}limit(){return this;}where(){return this;}}
class DB {
  constructor(){this.docs=new Map();this.auto=1;this.transactions=0;}
  collection(x){return new Col(this,x);} seed(path,val){this.docs.set(path,structuredClone(val));}
  snap(ref){const value=this.docs.get(ref.path);return {id:ref.id,exists:value!==undefined,data:()=>structuredClone(value)};}
  async runTransaction(cb){this.transactions++;let wrote=false;const changes=[];
    const tx={get:async ref=>{if(wrote)throw Error('read_after_write');if(ref instanceof Query)return {docs:[],size:0};return this.snap(ref);},
      create:(ref,data)=>{wrote=true;changes.push(['create',ref,data]);},
      set:(ref,data)=>{wrote=true;changes.push(['set',ref,data]);},
      update:(ref,data)=>{wrote=true;changes.push(['update',ref,data]);},
      delete:ref=>{wrote=true;changes.push(['delete',ref]);}};
    const result=await cb(tx);
    for(const [op,ref] of changes)if(op==='create'&&this.docs.has(ref.path))throw Error('already_exists');
    for(const [op,ref,value] of changes){if(op==='delete')this.docs.delete(ref.path);
      else this.docs.set(ref.path,op==='update'?{...this.docs.get(ref.path),...structuredClone(value)}:structuredClone(value));}
    return result;
  }
}
const now=()=>new Date('2026-11-22T14:00:00.000Z');
function call(db,auth,action,more={}){return T.run({db,auth,now,serverTimestamp:()=>123456,
  input:{institutionId:inst,batchId:'batch_1',action,...more}});}
const field={recordId:'field_import_1',type:'field',title:'العلوم'};
test('V6.57 pure validator rejects duplicate, unsupported, and oversized input',()=>{
  assert.throws(()=>L.records([],inst),/size_limit/);
  assert.throws(()=>L.records([field,field],inst),/invalid_record/);
  assert.throws(()=>L.records([{...field,type:'skill'}],inst),/invalid_record/);
  assert.throws(()=>L.records([{...field,recordId:'invalid!'}],inst),/invalid_record/);
  assert.throws(()=>L.records(Array.from({length:13},(_,i)=>({...field,recordId:'a'+i})),inst),/size_limit/);
});
test('V6.57 canonical digest is stable across map key order and detects changes',()=>{
  const a={title:'A',attrs:{z:1,a:2}},b={attrs:{a:2,z:1},title:'A'};
  assert.equal(L.digest(a),L.digest(b));assert.notEqual(L.digest(a),L.digest({...a,title:'B'}));
});
test('V6.57 never trusts imported publication/review/ownership flags',()=>{
  const result=L.records([{...field,status:'published',revision:55,ownerUid:'attacker',
    metadata:{notes:'source'}}],inst);
  assert.equal(result[0].status,undefined);assert.equal(result[0].ownerUid,undefined);
  assert.equal(result[0].metadata.notes,'source');
});
test('V6.57 refuses cross-tenant access and student writes',async()=>{
  const db=new DB();
  await assert.rejects(call(db,outsider,'start',{records:[field],sourceLabel:'مقرر'}),/unauthenticated_or_wrong_institution/);
  await assert.rejects(call(db,{uid:'learner',token:{institutionId:inst,role:'student',email_verified:true}},
    'start',{records:[field],sourceLabel:'مقرر'}),/permission_denied/);
  assert.equal(db.docs.size,0);
});
test('V6.57 staged item cannot overwrite pre-existing catalog records',async()=>{
  const db=new DB();db.seed(`institutions/${inst}/academy_catalog/${field.recordId}`,{recordId:field.recordId});
  await assert.rejects(call(db,owner,'start',{records:[field],sourceLabel:'file.json'}),/target_exists/);
  assert.equal(db.docs.size,1);
});
test('V6.57 guarded stage, submit, independent review, and draft application',async()=>{
  const db=new DB();
  let row=(await call(db,owner,'start',{records:[field],sourceLabel:'curriculum.json'})).batch;
  assert.equal(row.status,'staged');assert.equal(row.total,1);
  assert.equal((await call(db,owner,'status')).batch.status,'staged');
  await assert.rejects(call(db,owner,'advance',{expectedRevision:1}),/invalid_transition/);
  row=(await call(db,owner,'submit',{expectedRevision:1})).batch;
  await assert.rejects(call(db,owner,'approve',{expectedRevision:2,reason:'independent quality review'}),/permission_denied/);
  row=(await call(db,reviewer,'approve',{ownerUid:owner.uid,expectedRevision:2,reason:'Independent content examination'})).batch;
  assert.equal(row.status,'approved');assert.equal(row.reviewedBy,reviewer.uid);
  const applied=await call(db,owner,'advance',{expectedRevision:3});
  assert.equal(applied.batch.status,'completed');assert.equal(applied.createdId,field.recordId);
  const created=db.docs.get(`institutions/${inst}/academy_catalog/${field.recordId}`);
  assert.equal(created.status,'draft');assert.equal(created.revision,1);
  assert.equal(created.lastEditorUid,owner.uid);
  await assert.rejects(call(db,owner,'advance',{expectedRevision:4}),/invalid_transition/);
  const receipts=[...db.docs.keys()].filter(k=>k.includes('academy_curriculum_import_receipts/'));
  assert.equal(receipts.length,4);
});
test('V6.57 rechecks revisions, rejects unauthorized review, and never partially applies',async()=>{
  const db=new DB();await call(db,owner,'start',{records:[field],sourceLabel:'source'});
  await assert.rejects(call(db,owner,'submit',{expectedRevision:0}),/revision_conflict/);
  await assert.rejects(call(db,owner,'approve',{expectedRevision:1,reason:'valid explanation'}),/permission_denied/);
  const job=await call(db,owner,'status');assert.equal(job.batch.status,'staged');
});
test('V6.57 rejects tampered batch even if revision retained',async()=>{
  const db=new DB();await call(db,owner,'start',{records:[field],sourceLabel:'source'});
  const path=`institutions/${inst}/academy_curriculum_import_batches/${L.batchKey(inst,owner.uid,'batch_1')}`;
  db.seed(path,{...db.docs.get(path),records:[{...db.docs.get(path).records[0],title:'tampered'}]});
  await assert.rejects(call(db,owner,'status'),/integrity_failed/);
});
test('V6.57 audit receipt tampering is detected before a transition',async()=>{
  const db=new DB();await call(db,owner,'start',{records:[field],sourceLabel:'source'});
  const key=L.batchKey(inst,owner.uid,'batch_1');
  const path=`institutions/${inst}/academy_curriculum_import_receipts/${key}_r1`;
  db.seed(path,{...db.docs.get(path),digest:'deadbeef'});
  await assert.rejects(call(db,owner,'submit',{expectedRevision:1}),/audit_failed/);
});
test('V6.57 reject/cancel requires review reason and maintains state',async()=>{
  const db=new DB();await call(db,owner,'start',{records:[field],sourceLabel:'source'});
  await call(db,owner,'submit',{expectedRevision:1});
  await assert.rejects(call(db,reviewer,'reject',{ownerUid:owner.uid,expectedRevision:2,reason:'bad'}),/reason_required/);
  const row=(await call(db,reviewer,'reject',{ownerUid:owner.uid,expectedRevision:2,
    reason:'Incorrect curriculum provenance'})).batch;
  assert.equal(row.status,'rejected');
});

test('V6.57 preview is read-only and explicitly flags unpublished parents',async()=>{
  const db=new DB();
  const result=await call(db,owner,'preview',{records:[field,{recordId:'track_1',type:'track',title:'مسار',parentId:'discipline_1'}]});
  assert.equal(result.preview.total,2);
  assert.deepEqual(result.preview.awaitingPublishedParent,['track_1']);
  assert.equal(result.preview.createsDraftsOnly,true);
  assert.equal(db.docs.size,0);
});
test('V6.57 cannot apply child under unpublished or missing parent',async()=>{
  const db=new DB();const child={recordId:'disc_1',type:'discipline',title:'تخصص',parentId:'missing_field'};
  await call(db,owner,'start',{records:[child],sourceLabel:'specialization.csv'});
  await call(db,owner,'submit',{expectedRevision:1});
  await call(db,reviewer,'approve',{ownerUid:owner.uid,expectedRevision:2,reason:'Approved import source'});
  await assert.rejects(call(db,owner,'advance',{expectedRevision:3}),/parent_not_published/);
  assert.equal(db.docs.has(`institutions/${inst}/academy_catalog/disc_1`),false);
  const status=await call(db,owner,'status');
  assert.equal(status.batch.processed,0);assert.equal(status.batch.revision,3);
});
test('V6.57 refusing current-row collision protects against concurrent inserts after approval',async()=>{
  const db=new DB();await call(db,owner,'start',{records:[field],sourceLabel:'fields.csv'});
  await call(db,owner,'submit',{expectedRevision:1});
  await call(db,reviewer,'approve',{ownerUid:owner.uid,expectedRevision:2,reason:'Source has been reviewed'});
  db.seed(`institutions/${inst}/academy_catalog/${field.recordId}`,{recordId:field.recordId});
  await assert.rejects(call(db,owner,'advance',{expectedRevision:3}),/target_exists/);
  assert.equal((await call(db,owner,'status')).batch.processed,0);
});
test('V6.57 an author cannot approve even when author is admin',async()=>{
  const db=new DB();await call(db,sameAdmin,'start',{records:[field],sourceLabel:'fields.csv'});
  await call(db,sameAdmin,'submit',{expectedRevision:1});
  await assert.rejects(call(db,sameAdmin,'approve',{expectedRevision:2,reason:'My own approval'}),/separation_of_duties/);
  assert.equal((await call(db,sameAdmin,'status')).batch.status,'submitted');
});
test('V6.57 terminal cancel stays irreversible under revision guard',async()=>{
  const db=new DB();await call(db,owner,'start',{records:[field],sourceLabel:'field.csv'});
  await call(db,owner,'cancel',{expectedRevision:1});
  await assert.rejects(call(db,owner,'submit',{expectedRevision:2}),/invalid_transition/);
});
test('V6.57 expired review batch cannot resume',async()=>{
  const db=new DB();await call(db,owner,'start',{records:[field],sourceLabel:'field.csv'});
  await assert.rejects(T.run({db,auth:owner,input:{institutionId:inst,batchId:'batch_1',action:'status'},
    now:()=>new Date('2026-12-15T14:00:00.000Z'),serverTimestamp:()=>123}),/expired/);
});
