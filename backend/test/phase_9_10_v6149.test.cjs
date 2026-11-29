'use strict';
const {test}=require('node:test');const a=require('node:assert/strict');
const {formativeRecognition}=require('../functions/academy_course_progress_logic.cjs');
const O=require('../functions/academy_foundation_operations_logic.cjs');
const B=require('../functions/academy_foundation_backup_logic.cjs');
const T=require('../functions/academy_foundation_backup_transaction.cjs');
const root={uid:'root1',token:{email_verified:true,platformRoot:true}};
const student={uid:'student1',token:{email_verified:true,role:'student'}};
const metrics=(p,t,l)=>({participatedActivities:p,publishedActivities:t,lessonsAllActivitiesParticipated:l});
test('empty training has no badge, points count distinct activities only',()=>{
 a.deepEqual(formativeRecognition(metrics(0,0,0)),{scope:'private_formative_loaded_page_only',points:0,badges:[]});
 a.deepEqual(formativeRecognition({...metrics(1,2,0),attempts:100}),{scope:'private_formative_loaded_page_only',points:10,badges:['first_participation']});
 a.deepEqual(formativeRecognition(metrics(2,2,1)).badges,['first_participation','all_activities_in_a_lesson','all_loaded_activities']);
});
test('invalid recognition counters fail closed',()=>{for(const row of [metrics(3,2,1),metrics(0,0,1),metrics(-1,3,0),metrics('1',3,0)])a.throws(()=>formativeRecognition(row),/integrity_failed/);});
test('operation filters and cursor enforce scope and types',()=>{
 a.deepEqual(O.validatePage({status:'failed',limit:20}),{status:'failed',limit:20,cursor:null});
 for(const input of [{status:'all'},{status:1},{limit:'20'},{limit:1.5}])a.throws(()=>O.validatePage(input));
 a.doesNotThrow(()=>O.validateCursorRecord({status:'pending',createdAtMs:100},'pending'));
 a.throws(()=>O.validateCursorRecord({status:'completed',createdAtMs:100},'pending'));
 a.throws(()=>O.validateCursorRecord({status:'pending',createdAtMs:'100'},'pending'));
 a.throws(()=>O.validateOperation({operationId:['a'.repeat(32)]},root));
});
test('stale cutoff uses server milliseconds and exactly thirty minutes',()=>{a.equal(O.staleCutoff(3600000),1800000);a.throws(()=>O.staleCutoff('3600000'));});
function fake(){let rows=new Map(),seq=0,fail=false;const db={collection(name){return {doc(id=`id${++seq}`){return {id,path:`${name}/${id}`}}}},async runTransaction(fn){const staged=structuredClone(rows);const out=await fn({async get(ref){return {exists:rows.has(ref.path),data:()=>structuredClone(rows.get(ref.path))}},set(ref,v){staged.set(ref.path,v)},update(ref,v){if(!staged.has(ref.path))throw Error('missing');staged.set(ref.path,{...staged.get(ref.path),...v})},create(ref,v){if(fail&&ref.path.startsWith('foundation_audit/'))throw Error('audit_failure');if(staged.has(ref.path))throw Error('already_exists');staged.set(ref.path,v)}});rows=staged;return out}};return {db,rows:()=>rows,fail:()=>{fail=true}};}
const create=(f,auth=root)=>T.createSettingsBackup({db:f.db,auth,timestamp:()=>123});
function journal(f,snapshotId){const operation={id:'operation',path:'foundation_operations/operation'};f.rows().set(operation.path,{kind:'settings_restore',status:'pending',actorUid:root.uid,snapshotId});return operation;}
const restore=(f,operation,input,auth=root)=>T.commitSettingsRestore({db:f.db,auth,input,operation,timestamp:()=>123,now:()=>456});
const plan=(saved,current)=>({snapshotId:saved.snapshotId,expectedSha256:saved.sha256,expectedCurrentSha256:B.checksum(current),confirm:'RESTORE_FOUNDATION_SETTINGS'});
test('backup and audit are atomic, allowlist excludes other settings',async()=>{
 const f=fake();f.rows().set('foundation_settings/registrationEnabled',{value:true});f.rows().set('foundation_settings/secret',{value:'not included'});
 const result=await create(f);a.equal(result.settingsCount,1);a.deepEqual(f.rows().get(`foundation_settings_backups/${result.snapshotId}`).settings,{registrationEnabled:true});
 a.equal([...f.rows().values()].filter(r=>r.action==='settings_backup_created').length,1);
 const before=structuredClone(f.rows());f.fail();await a.rejects(create(f),/audit_failure/);a.deepEqual(f.rows(),before);await a.rejects(create(f,student),/foundation_root_required/);
});
test('restore requires explicit confirmation and atomically completes journal and audit',async()=>{
 const f=fake();f.rows().set('foundation_settings/registrationEnabled',{value:true});const saved=await create(f);
 f.rows().set('foundation_settings/registrationEnabled',{value:false});const op=journal(f,saved.snapshotId),input=plan(saved,{registrationEnabled:false});
 await a.rejects(restore(f,op,{...input,confirm:''}),/invalid_backup_restore_request/);
 a.equal((await restore(f,op,input)).restored,true);a.equal(f.rows().get('foundation_settings/registrationEnabled').value,true);a.equal(f.rows().get(op.path).status,'completed');a.equal([...f.rows().values()].filter(r=>r.action==='settings_backup_restored').length,1);
 await a.rejects(restore(f,op,input),/invalid_restore_operation/);
});
test('changed settings after preview, altered snapshot and audit failure do not mutate state',async()=>{
 const f=fake();f.rows().set('foundation_settings/registrationEnabled',{value:true});const saved=await create(f);const op=journal(f,saved.snapshotId);const input=plan(saved,{registrationEnabled:false});const before=structuredClone(f.rows());
 await a.rejects(restore(f,op,input),/invalid_restore_preview_conflict/);a.deepEqual(f.rows(),before);
 const key=`foundation_settings_backups/${saved.snapshotId}`;f.rows().get(key).settings.registrationEnabled=false;const corrupt=structuredClone(f.rows());await a.rejects(restore(f,op,plan(saved,{registrationEnabled:true})),/integrity_failure/);a.deepEqual(f.rows(),corrupt);
 f.rows().set(key,before.get(key));f.fail();await a.rejects(restore(f,op,plan(saved,{registrationEnabled:true})),/audit_failure/);a.deepEqual(f.rows(),before);
});

test('failure reconciliation never downgrades completed journals',async()=>{
 const f=fake();const op=journal(f,'backup');a.equal(await T.markRestoreFailed({db:f.db,operation:op,now:()=>100}),true);a.equal(f.rows().get(op.path).status,'failed');
 f.rows().get(op.path).status='completed';const before=structuredClone(f.rows());a.equal(await T.markRestoreFailed({db:f.db,operation:op,now:()=>200}),false);a.deepEqual(f.rows(),before);
});
