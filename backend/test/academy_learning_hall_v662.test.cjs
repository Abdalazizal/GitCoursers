'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Logic=require('../functions/academy_learning_hall_journal_logic.cjs');
const {runLearningHallJournal}=require('../functions/academy_learning_hall_journal_transaction.cjs');
const auth={uid:'studentOne',token:{institutionId:'school123',email_verified:true,role:'student'}};
const base={institutionId:'school123',lessonId:'lessonOne',cohortId:'cohortOne',
  mediaKind:'video',sourceHash:'a'.repeat(64)};
const save={...base,action:'save',expectedRevision:0,consent:true,
  note:'مراجعة نقطة مهمة',positionMs:12000,durationMs:60000,page:0,
  anchors:[{at:10000,label:'تعريف'}]};
function fake(){
  const memory=new Map(),calls=[];
  const ref=(key)=>({id:key.split('/').at(-1),key,
    collection:(c)=>collection(`${key}/${c}`)});
  const collection=(key)=>({doc:(id)=>ref(`${key}/${id}`)});
  const db={collection:(c)=>collection(c),runTransaction:async(fn)=>{
    const operations=[];
    const tx={get:async(r)=>({exists:memory.has(r.key),
      data:()=>structuredClone(memory.get(r.key))}),
      create:(r,row)=>operations.push({type:'create',key:r.key,row}),
      set:(r,row)=>operations.push({type:'set',key:r.key,row})};
    const outcome=await fn(tx);
    for(const op of operations){
      if(op.type==='create'&&memory.has(op.key))throw Error('already_exists');
      memory.set(op.key,structuredClone(op.row));calls.push(op);
    }
    return outcome;
  }};
  let sourceVersion='2026-11-22T10:00:00Z';let proof='enrollment-001';let allowed=true;
  const authorize=async()=>{
    if(!allowed)throw Error('permission_denied');
    return {proof:{enrollmentRecordId:proof},sourceVersion};
  };
  const run=(input,user=auth)=>runLearningHallJournal({db,auth:user,input,
    authorize,now:()=>new Date('2026-11-22T12:00:00.000Z')});
  return {run,memory,calls,changeSource:(v)=>sourceVersion=v,
    changeProof:(v)=>proof=v,deny:()=>allowed=false};
}
test('journal validates consent, strict fields, safe positions, and hashes',()=>{
  assert.throws(()=>Logic.validateRequest({...save,consent:false}),/consent/);
  assert.throws(()=>Logic.validateRequest({...save,officialScore:99}),/unexpected/);
  assert.throws(()=>Logic.validateRequest({...save,sourceHash:'invalid'}),/source/);
  assert.throws(()=>Logic.validateRequest({...save,positionMs:90000}),/position/);
  assert.throws(()=>Logic.validateRequest({...save,anchors:[{at:1,label:'x'},{at:1,label:'x'}]}),/anchor/);
  assert.throws(()=>Logic.validateRequest({...save,mediaKind:'pdf',positionMs:1000}),/position/);
  assert.throws(()=>Logic.validateRequest({...save,mediaKind:'video',page:3}),/page/);
  assert.throws(()=>Logic.validateRequest({...save,note:'X'.repeat(1501)}),/note/);
});
test('server-authenticated journal saved and fetched with exact version',async()=>{
  const f=fake();const response=await f.run(save);
  assert.equal(response.revision,1);assert.equal(response.scope,Logic.PUBLIC_SCOPE);
  assert.equal(response.item.note,'مراجعة نقطة مهمة');
  const read=await f.run({...base,action:'read'});
  assert.deepEqual(read,response);assert.equal(f.calls.length,2);
  assert.ok(f.calls.some(x=>x.key.includes('academy_learning_hall_private_audit')));
  assert.ok(f.calls.every(x=>!JSON.stringify(x.row).includes('officialScore')));
});
test('CAS refuses stale device changes without changing the saved state',async()=>{
  const f=fake();await f.run(save);const count=f.calls.length;
  await assert.rejects(f.run({...save,note:'stale'}),/revision_conflict/);
  assert.equal(f.calls.length,count);
  const updated=await f.run({...save,expectedRevision:1,note:'new'});
  assert.equal(updated.revision,2);assert.equal(updated.item.note,'new');
});
test('only same enrolled student reads their own record, not another account',async()=>{
  const f=fake();await f.run(save);
  const other={uid:'studentTwo',token:{...auth.token}};
  const read=await f.run({...base,action:'read'},other);
  assert.equal(read.revision,0);assert.equal(read.item,null);
  const unauthorized={uid:'studentOne',token:{...auth.token,role:'teacher'}};
  await assert.rejects(f.run({...base,action:'read'},unauthorized),/permission_denied/);
  const anotherSchool={uid:'studentOne',token:{...auth.token,institutionId:'otherSchool'}};
  await assert.rejects(f.run({...base,action:'read'},anotherSchool),/permission_denied/);
});
test('source changed requires explicit review; read visibly flags it',async()=>{
  const f=fake();await f.run(save);f.changeSource('2026-11-23T10:00:00Z');
  const read=await f.run({...base,action:'read'});
  assert.equal(read.sourceChanged,true);
  await assert.rejects(f.run({...save,expectedRevision:1}),/source_review_required/);
  const updated=await f.run({...save,expectedRevision:1,acknowledgeSourceChange:true});
  assert.equal(updated.sourceChanged,false);
});
test('enrollment changes are never silently migrated',async()=>{
  const f=fake();await f.run(save);f.changeProof('different-course-enrollment');
  await assert.rejects(f.run({...base,action:'read'}),/enrollment_changed/);
  await assert.rejects(f.run({...save,expectedRevision:1}),/enrollment_changed/);
});
test('revoked access is rejected even for student own previous note',async()=>{
  const f=fake();await f.run(save);f.deny();
  await assert.rejects(f.run({...base,action:'read'}),/permission_denied/);
});
test('audited receipt detects edits to private document',async()=>{
  const f=fake();await f.run(save);
  const key=[...f.memory.keys()].find(x=>x.includes('academy_learning_hall_private/') &&
    !x.includes('_audit'));
  f.memory.get(key).note='tampered';
  await assert.rejects(f.run({...base,action:'read'}),/audit_integrity_failed/);
});
test('tombstone delete remains revision-safe and cannot be read as live note',async()=>{
  const f=fake();await f.run(save);
  const removed=await f.run({...base,action:'remove',expectedRevision:1});
  assert.equal(removed.item,null);assert.equal(removed.revision,2);
  await assert.rejects(f.run({...base,action:'remove',expectedRevision:2}),/record_missing/);
  await assert.rejects(f.run({...save,expectedRevision:0}),/revision_conflict/);
  const newNote=await f.run({...save,expectedRevision:2,note:'restarted'});
  assert.equal(newNote.revision,3);
});
