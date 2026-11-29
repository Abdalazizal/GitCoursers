'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const OCR=require('../functions/academy_curriculum_ocr_logic.cjs');
const Logic=require('../functions/academy_curriculum_workspace_logic.cjs');
const Service=require('../functions/academy_curriculum_workspace_transaction.cjs');
const png=Buffer.from([137,80,78,71,13,10,26,10,0,1,2]);
const file={consent:true,mimeType:'image/png',fileName:'chapter.png',base64:png.toString('base64')};
const validBundle={kind:'smart_horizons_academy_curriculum',schemaVersion:1,nodes:[
  {id:'field_1',type:'field',title:'المجال',parentId:null,archived:false,status:'draft',durationSeconds:30},
  {id:'disc_1',type:'discipline',title:'التخصص',parentId:'field_1',archived:false,status:'draft',durationSeconds:30}
],links:[]};
const auth=(uid='teacher_01')=>({uid,token:{email_verified:true,institutionId:'inst_01',role:'teacher'}});
class FakeDoc {
  constructor(map,key){this.map=map;this.key=key;}
  collection(name){return new FakeDoc(this.map,this.key+'/'+name);}
  doc(id){return new FakeDoc(this.map,this.key+'/'+id);}
  async get(){const v=this.map.get(this.key);return {exists:!!v,data:()=>v};}
}
class FakeDb {
  constructor(){this.map=new Map();}
  collection(name){return new FakeDoc(this.map,name);}
  async runTransaction(fn){
    const writes=[];
    const tx={get:doc=>doc.get(),set:(doc,val)=>writes.push(['set',doc.key,structuredClone(val)]),
      create:(doc,val)=>writes.push(['create',doc.key,structuredClone(val)])};
    const result=await fn(tx);
    for(const [op,key] of writes)if(op==='create'&&this.map.has(key))throw Error('snapshot_exists');
    for(const [,key,value] of writes)this.map.set(key,value);
    return result;
  }
}
test('OCR rejects data absent explicit cloud-processing consent',()=>{
  assert.throws(()=>OCR.readFile({...file,consent:false}),/ocr_consent_required/);
});
test('OCR validates image signature and strict base64',()=>{
  assert.equal(OCR.readFile(file).sha256.length,64);
  assert.throws(()=>OCR.readFile({...file,base64:Buffer.from('bad').toString('base64')}),/ocr_invalid_file/);
  assert.throws(()=>OCR.readFile({...file,mimeType:'image/jpeg'}),/ocr_invalid_file/);
  assert.throws(()=>OCR.readFile({...file,base64:file.base64+'='}),/ocr_invalid_file/);
});
test('OCR accepts scanned PDF and rejects encrypted PDF',()=>{
  const b=Buffer.from('%PDF-1.4\n1 0 obj\n');
  assert.equal(OCR.readFile({consent:true,fileName:'scan.pdf',mimeType:'application/pdf',base64:b.toString('base64')}).mime,'application/pdf');
  const encrypted=Buffer.from('%PDF-1.4\n/Encrypt 3 0 R');
  assert.throws(()=>OCR.readFile({consent:true,fileName:'scan.pdf',mimeType:'application/pdf',base64:encrypted.toString('base64')}),/ocr_encrypted_pdf/);
});
test('OCR response preserves text, pages and confidence and marks review',()=>{
  const r=OCR.normalizeResponse({document:{text:'الوحدة الأولى',pages:[{blocks:[{layout:{confidence:0.8}}]}]}});
  assert.equal(r.text,'الوحدة الأولى');assert.equal(r.pages,1);
  assert.equal(r.confidence,0.8);assert.equal(r.requiresHumanReview,true);
});
test('OCR provider invokes real Document AI process URL and rawDocument, not fake text',async()=>{
  let captured;
  const r=await OCR.requestDocumentAi(OCR.readFile(file),{
    project:'academy-ocr-project',location:'eu',processor:'p123456',
    tokenProvider:async()=>'fake-token-long-enough',
    fetcher:async(url,init)=>{captured={url,init};return {ok:true,json:async()=>({document:{text:'نص حقيقي',pages:[{}]}})};}
  });
  assert.match(captured.url,/eu-documentai\.googleapis\.com\/v1\/projects\/academy-ocr-project\/locations\/eu\/processors\/p123456:process/);
  assert.deepEqual(JSON.parse(captured.init.body).rawDocument.mimeType,'image/png');
  assert.equal(r.text,'نص حقيقي');
});
test('OCR rejects missing processor configuration and provider failures',async()=>{
  await assert.rejects(OCR.requestDocumentAi(OCR.readFile(file),{
    project:'academy-ocr-project',location:'eu',processor:'',tokenProvider:async()=>''}),/ocr_service_not_configured/);
  await assert.rejects(OCR.requestDocumentAi(OCR.readFile(file),{
    project:'academy-ocr-project',location:'eu',processor:'p123',tokenProvider:async()=>'long-token-string',
    fetcher:async()=>({ok:false,status:403})}),/ocr_provider_rejected_403/);
});
test('Sync rejects malformed hierarchy and cyclic prerequisites',()=>{
  assert.equal(Logic.validateBundle(validBundle).nodes.length,2);
  assert.throws(()=>Logic.validateBundle({...validBundle,nodes:[...validBundle.nodes,{...validBundle.nodes[0]}]}),/workspace_invalid_node/);
  assert.throws(()=>Logic.validateBundle({...validBundle,nodes:[{...validBundle.nodes[0],parentId:'disc_1'},validBundle.nodes[1]]}),/workspace_invalid_parent/);
  const more={...validBundle,nodes:[...validBundle.nodes,
    {id:'course_1',type:'course',title:'دورة',parentId:'program_1',status:'draft',archived:false},
    {id:'program_1',type:'program',title:'برنامج',parentId:'track_1',status:'draft',archived:false},
    {id:'track_1',type:'track',title:'مسار',parentId:'disc_1',status:'draft',archived:false},
    {id:'unit_1',type:'unit',title:'وحدة',parentId:'course_1',status:'draft',archived:false},
    {id:'lesson_1',type:'lesson',title:'درس أول',parentId:'unit_1',status:'draft',archived:false},
    {id:'lesson_2',type:'lesson',title:'درس ثان',parentId:'unit_1',status:'draft',archived:false}],
    links:[{id:'link_1',beforeId:'lesson_1',afterId:'lesson_2'},
      {id:'link_2',beforeId:'lesson_2',afterId:'lesson_1'}]};
  assert.throws(()=>Logic.validateBundle(more),/workspace_cycle/);
});
test('Sync private workspace supports create pull, optimistic concurrency, immutable version history',async()=>{
  const db=new FakeDb(),input={institutionId:'inst_01'};
  assert.equal((await Service.run({db,auth:auth(),input:{...input,action:'pull'}})).revision,0);
  const r=await Service.run({db,auth:auth(),input:{...input,action:'push',expectedRevision:0,bundle:validBundle}});
  assert.equal(r.revision,1);
  const pull=await Service.run({db,auth:auth(),input:{...input,action:'pull'}});
  assert.equal(pull.digest,Logic.digest(validBundle));
  assert.equal(pull.workspaceOnly,true);
  assert.equal((await Service.run({db,auth:auth(),input:{...input,action:'history'}})).items[0],1);
  await assert.rejects(Service.run({db,auth:auth(),input:{...input,action:'push',expectedRevision:0,bundle:validBundle}}),/revision_conflict/);
  const unchanged=await Service.run({db,auth:auth(),input:{...input,action:'push',expectedRevision:1,bundle:validBundle}});
  assert.equal(unchanged.unchanged,true);
  assert.equal(db.map.size,2);
});
test('Sync restores an immutable old version without modifying public catalog',async()=>{
  const db=new FakeDb(),identity={institutionId:'inst_01'},who=auth();
  await Service.run({db,auth:who,input:{...identity,action:'push',expectedRevision:0,bundle:validBundle}});
  const updated=structuredClone(validBundle);updated.nodes[0].title='مجال محدث';
  await Service.run({db,auth:who,input:{...identity,action:'push',expectedRevision:1,bundle:updated}});
  const restored=await Service.run({db,auth:who,input:{...identity,action:'restore',expectedRevision:2,restoreRevision:1}});
  assert.equal(restored.revision,3);
  const pull=await Service.run({db,auth:who,input:{...identity,action:'pull'}});
  assert.equal(pull.bundle.nodes[0].title,'المجال');
  assert.equal(db.map.size,4);
  assert.ok([...db.map.keys()].every(k=>!k.includes('academy_catalog')));
});
test('Sync cannot access other staff workspace or another institution',async()=>{
  const db=new FakeDb(),identity={institutionId:'inst_01'};
  await Service.run({db,auth:auth(),input:{...identity,action:'push',expectedRevision:0,bundle:validBundle}});
  assert.equal((await Service.run({db,auth:auth('teacher_02'),input:{...identity,action:'pull'}})).revision,0);
  await assert.rejects(Service.run({db,auth:auth(),input:{institutionId:'inst_02',action:'pull'}}),/permission_denied/);
  await assert.rejects(Service.run({db,auth:{uid:'student_01',token:{email_verified:true,institutionId:'inst_01',role:'student'}},input:{...identity,action:'pull'}}),/permission_denied/);
});
