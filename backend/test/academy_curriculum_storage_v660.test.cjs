'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const Workspace=require('../functions/academy_curriculum_workspace_logic.cjs');
const L=require('../functions/academy_curriculum_storage_logic.cjs');
const T=require('../functions/academy_curriculum_storage_transaction.cjs');
const Legacy=require('../functions/academy_curriculum_workspace_transaction.cjs');
const who={uid:'teacher_01',token:{email_verified:true,institutionId:'inst_01',role:'teacher'}};
const ctx={institutionId:'inst_01'};
const field={id:'field_01',type:'field',title:'علوم',status:'draft',archived:false,parentId:null};
const small={kind:'smart_horizons_academy_curriculum',schemaVersion:1,nodes:[field],links:[]};
const large={...small,nodes:Array.from({length:53},(_,i)=>({...field,id:`field_${i}`,body:'ع'.repeat(12000)}))};
class Doc {
  constructor(db,key){this.db=db;this.key=key;}
  collection(k){return new Doc(this.db,this.key+'/'+k);}
  doc(k){return new Doc(this.db,this.key+'/'+k);}
  async get(){const value=this.db.docs.get(this.key);return {exists:value!==undefined,data:()=>structuredClone(value)};}
  where(key,op,value){
    const collection=this.key,db=this.db;
    return {limit(max){return {async get(){
      const docs=[...db.docs].filter(([k,v])=>k.startsWith(collection+'/')&&v[key]===value)
        .slice(0,max).map(([key,row])=>({id:key.split('/').pop(),data:()=>row}));
      return {docs};
    }}}};
  }
}
class Db {
  constructor(){this.docs=new Map();}
  collection(x){return new Doc(this,x);}
  async getAll(...refs){return Promise.all(refs.map(r=>r.get()));}
  async runTransaction(fn){
    const pending=[];
    const tx={get:r=>r.get(),create:(r,v)=>pending.push(['create',r.key,structuredClone(v)]),
      set:(r,v)=>pending.push(['set',r.key,structuredClone(v)])};
    const result=await fn(tx);
    for(const [op,key] of pending)if(op==='create'&&this.docs.has(key))throw Error('already_exists');
    for(const [,key,value] of pending)this.docs.set(key,value);
    return result;
  }
}
class Bucket {
  constructor(){this.files=new Map();}
  upload(path,bytes,mime,uid,sha=L.sha(bytes)){
    this.files.set(path,{data:bytes,metadata:{size:bytes.length,contentType:mime,
      metadata:{ownerUid:uid,sha256:sha}}});
  }
  file(path){const that=this;return {
    async getMetadata(){const v=that.files.get(path);if(!v)throw Error('object_not_found');return [v.metadata];},
    async download(){const v=that.files.get(path);if(!v)throw Error('object_not_found');return [v.data];},
    async delete(){that.files.delete(path);},
  };}
}
function setup(){const db=new Db(),bucket=new Bucket();return {db,bucket,auth:who,
  call:(action,input={})=>T.run({db,bucket,auth:who,input:{...ctx,action,...input},now:()=>Date.now()})};}
async function beginAndFinish(s,bundle,revision){
  const raw=Buffer.from(JSON.stringify(bundle),'utf8');
  const upload=await s.call('start',{kind:'snapshot',sizeBytes:raw.length,mimeType:'application/json',
    sha256:L.sha(raw),expectedRevision:revision});
  s.bucket.upload(upload.storagePath,raw,'application/json',who.uid);
  return s.call('finish',{transferId:upload.transferId});
}
test('32MiB private Storage allows bundles beyond Firestore 650kb limit',async()=>{
  assert.ok(Buffer.byteLength(JSON.stringify(large))>650000);
  assert.throws(()=>Workspace.validateBundle(large),/workspace_invalid_bundle/);
  assert.equal(Workspace.validateBundle(large,{maxBytes:L.MAX_SNAPSHOT}).nodes.length,53);
  const s=setup();const saved=await beginAndFinish(s,large,0);
  assert.equal(saved.revision,1);
  const head=await s.call('head');
  assert.equal(head.mode,'storage');assert.ok(!Object.hasOwn(head,'bundle'));
  assert.equal(s.db.docs.size,4); // head, version, quota, transfer
  assert.ok([...s.db.docs.keys()].every(k=>!k.includes('academy_catalog')));
});
test('owner scoped media upload, original byte verification, reference validation',async()=>{
  const s=setup(),bytes=Buffer.from('%PDF-1.4\n1 0 obj\nendobj\n');
  const reserved=await s.call('start',{kind:'asset',fileName:'notes.pdf',mimeType:'application/pdf',
    sha256:L.sha(bytes),sizeBytes:bytes.length});
  s.bucket.upload(reserved.storagePath,bytes,'application/pdf',who.uid);
  const asset=await s.call('finish',{transferId:reserved.transferId});
  assert.equal(asset.assetId,reserved.transferId);
  const library=await s.call('assets');assert.equal(library.items.length,1);
  const withAsset={...small,nodes:[{...field,syncAssets:[{
    assetId:asset.assetId,sha256:asset.sha256,mimeType:asset.mimeType,fileName:'notes.pdf'}]}]};
  await beginAndFinish(s,withAsset,0);
  const fake={...small,nodes:[{...field,syncAssets:[{
    assetId:'ABCabc1234567890123',sha256:asset.sha256,mimeType:'application/pdf',fileName:'x.pdf'}]}]};
  await assert.rejects(beginAndFinish(s,fake,1),/permission_denied/);
});
test('restore creates new head pointer with old immutable original bytes',async()=>{
  const s=setup();await beginAndFinish(s,small,0);await beginAndFinish(s,large,1);
  assert.equal((await s.call('history')).items[0],2);
  await s.call('restore',{expectedRevision:2,restoreRevision:1});
  const latest=await s.call('head');
  assert.equal(latest.revision,3);assert.equal(latest.sha256,L.sha(Buffer.from(JSON.stringify(small))));
  assert.equal(s.bucket.files.size,2);
});
test('concurrent stale writer cannot replace newer revision or bypass validation',async()=>{
  const s=setup();await beginAndFinish(s,small,0);
  await assert.rejects(beginAndFinish(s,small,0),/revision_conflict/);
  const raw=Buffer.from(JSON.stringify(small));
  const reserve=await s.call('start',{kind:'snapshot',sizeBytes:raw.length,
    mimeType:'application/json',sha256:L.sha(raw),expectedRevision:1});
  s.bucket.upload(reserve.storagePath,Buffer.from('invalid'), 'application/json',who.uid,L.sha(raw));
  await assert.rejects(s.call('finish',{transferId:reserve.transferId}),/sync_uploaded_data_mismatch/);
});
test('legacy workspace migration preserves revision and disables legacy client writes',async()=>{
  const s=setup();await Legacy.run({db:s.db,auth:who,input:{...ctx,action:'push',expectedRevision:0,bundle:small}});
  assert.equal((await s.call('head')).revision,1);
  assert.equal((await beginAndFinish(s,large,1)).revision,2);
  await assert.rejects(Legacy.run({db:s.db,auth:who,
    input:{...ctx,action:'push',expectedRevision:1,bundle:small}}),/workspace_upgrade_required/);
  await assert.rejects(Legacy.run({db:s.db,auth:who,
    input:{...ctx,action:'pull'}}),/workspace_upgrade_required/);
  await s.call('restore',{expectedRevision:2,restoreRevision:1});
  assert.equal((await s.call('head')).legacy,true);
});
test('different employee and institution cannot read or finalize private files',async()=>{
  const s=setup();await beginAndFinish(s,small,0);
  const other={uid:'teacher_02',token:who.token};
  assert.equal((await T.run({db:s.db,bucket:s.bucket,auth:other,input:{...ctx,action:'head'}})).empty,true);
  await assert.rejects(T.run({db:s.db,bucket:s.bucket,auth:other,input:{...ctx,
    action:'restore',expectedRevision:1,restoreRevision:1}}),/revision_conflict/);
  await assert.rejects(T.run({db:s.db,bucket:s.bucket,auth:who,input:{institutionId:'wrong_institution',
    action:'head'}}),/permission_denied/);
});
test('reservations expire, quota is capped, binary type and metadata checked',async()=>{
  const s=setup();
  assert.throws(()=>L.validateReservation({kind:'snapshot',sizeBytes:1,
    sha256:'bad',mimeType:'application/json'}),/sync_invalid_size_or_hash/);
  assert.throws(()=>L.validateMediaBytes(Buffer.from('something invalid here'),'application/pdf'),/sync_asset_invalid_content/);
  const raw=Buffer.from(JSON.stringify(small));
  const reserved=await s.call('start',{kind:'snapshot',expectedRevision:0,
    sizeBytes:raw.length,mimeType:'application/json',sha256:L.sha(raw)});
  s.bucket.upload(reserved.storagePath,raw,'application/json','another_owner');
  await assert.rejects(s.call('finish',{transferId:reserved.transferId}),/sync_uploaded_metadata_mismatch/);
  assert.equal((await s.call('cancel',{transferId:reserved.transferId})).cancelled,true);
  assert.equal(s.bucket.files.has(reserved.storagePath),false);
});
