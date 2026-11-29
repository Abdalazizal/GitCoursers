'use strict';
const {test}=require('node:test');const a=require('node:assert/strict');
const A=require('../functions/academy_learning_hall_assistant_logic.cjs');
const D=require('../functions/academy_learning_hall_discussion_logic.cjs');
const L=require('../functions/academy_foundation_operations_logic.cjs');
const {commitConfig}=require('../functions/academy_foundation_config_transaction.cjs');
const scope={institutionId:'school1',courseId:'course1',lessonId:'lesson1',cohortId:'cohort1'};
const auth={uid:'root1',token:{email_verified:true,platformRoot:true}};
const release={channel:'stable',version:'6.147.0+353',minBuild:353,notes:'ملاحظة\nإصدار',maintenance:false};
const integration={service:'calendar',enabled:true,endpoint:'https://api.example.com/v1'};
const sources=[{id:'B1P1'},{id:'B1P2'}];
test('citation check deduplicates known codes, marks unknown and remains advisory',()=>{
 a.deepEqual(A.citationReview('[B1P1] [b1p1] [B9P2]',sources),{status:'unknown_reference',knownIds:['B1P1'],unknownIds:['B9P2'],requiresHumanReview:true});
 a.equal(A.citationReview('لا يوجد مرجع',sources).status,'no_reference');
 a.equal(A.citationReview('[ B1P2 ]',sources).status,'references_present');
});
test('community permits multiline text without HTML, links or controls',()=>{
 a.equal(D.validateText('السطر الأول\nالسطر الثاني'),'السطر الأول\nالسطر الثاني');
 for(const text of ['سؤال\u0000آخر','<p>نص</p>','https://example.org'])a.throws(()=>D.validateText(text),/invalid_discussion_text/);
 for(const action of ['constructor','toString','__proto__'])a.throws(()=>D.request({...scope,action}),/invalid_discussion_request/);
});
test('moderation reasons reject links, controls and markup',()=>{
 for(const reason of ['هذا سبب <script>','سبب https://example.org','سبب\u0000 للمراجعة']){
  a.throws(()=>D.request({...scope,action:'report',postId:'a',reason}),/invalid_discussion_report/);
  a.throws(()=>D.request({...scope,action:'moderate',postId:'a',expectedRevision:1,decision:'approve',reason}),/invalid_discussion_moderation/);
  a.throws(()=>D.request({...scope,action:'resolveReport',reportId:'a',expectedRevision:1,decision:'confirm',reason}),/invalid_discussion_report_decision/);
 }
});
test('integration rejects local names, literal and alternate IPs, credentials and secret query',()=>{
 for(const endpoint of ['https://localhost/x','https://srv.local/x','https://srv.internal/x','https://10.0.0.1/','https://2130706433/','https://0x7f000001/','https://127.1/','https://8.8.8.8/','https://api.example.com/?key=x','https://a:b@api.example.com/'])a.throws(()=>L.validateIntegration({...integration,endpoint},auth),/invalid_integration_endpoint/);
 a.equal(L.validateIntegration(integration,auth).endpoint,integration.endpoint);
});
test('release metadata is type strict and supports ordinary multiline notes',()=>{
 a.equal(L.validateRelease(release,auth).notes,release.notes);
 for(const patch of [{version:['6.147.0']},{notes:123},{maintenance:'false'},{notes:'a\u0000b'}])a.throws(()=>L.validateRelease({...release,...patch},auth),/invalid_release_/);
});
function fake(){let rows=new Map(),seq=0,fail=false;const db={collection(name){return {doc(id=`audit${++seq}`){return {path:`${name}/${id}`}}}},async runTransaction(fn){const staged=new Map(rows);const out=await fn({async get(ref){return {exists:rows.has(ref.path),data:()=>rows.get(ref.path)}},set(ref,v){staged.set(ref.path,v)},create(ref,v){if(fail)throw Error('audit_failure');if(staged.has(ref.path))throw Error('already_exists');staged.set(ref.path,v)}});rows=staged;return out}};return {db,rows:()=>rows,fail:()=>{fail=true}};}
const commit=(f,input,kind='release',actor=auth)=>commitConfig({db:f.db,auth:actor,input,kind,timestamp:()=>123});
test('configuration transaction writes metadata and audit together and increments revision',async()=>{
 const f=fake();a.equal((await commit(f,{...release,expectedRevision:0})).revision,1);
 a.equal((await commit(f,{...release,expectedRevision:1})).revision,2);
 a.equal((await commit(f,{...integration,expectedRevision:0},'integration')).revision,1);
 a.equal(f.rows().size,5);a.equal(f.rows().get('foundation_releases/stable').revision,2);
 a.equal([...f.rows().values()].filter(v=>v.action==='release_published').length,2);
});
test('stale revision and unauthorized configuration leave data and audit unchanged',async()=>{
 const f=fake();await commit(f,{...release,expectedRevision:0});const before=structuredClone(f.rows());
 await a.rejects(commit(f,{...release,expectedRevision:0}),/revision_conflict/);
 await a.rejects(commit(f,integration,'integration',{uid:'student',token:{email_verified:true}}),/foundation_root_required/);
 a.deepEqual(f.rows(),before);
});
test('audit failure rolls back configuration, corrupt revision fails closed',async()=>{
 const f=fake();f.fail();await a.rejects(commit(f,{...release,expectedRevision:0}),/audit_failure/);a.equal(f.rows().size,0);
 for(const revision of [-1,1.1,Number.MAX_SAFE_INTEGER,'1'])a.throws(()=>L.nextConfigRevision({revision},0),/invalid_config_revision/);
});
