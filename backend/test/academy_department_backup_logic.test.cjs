'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const B=require('../functions/academy_department_backup_logic.cjs');
const base={institutionId:'school_01',departmentId:'dept_1',asOf:'2026-11-20T05:00:00Z'};
const records=Object.fromEntries(Object.keys(B.COLLECTIONS).map(key=>[key,[]]));
records.academy_department_records=[{id:'staff_1',value:{...base,
  recordId:'staff_1',type:'staff',current:{active:true,title:'المعلم'}}}];
test('independent bucket must be a separately provisioned bucket',()=>{
  assert.equal(B.assertBackupBucket('shca-independent-archives','shca-default'),
    'shca-independent-archives');
  assert.throws(()=>B.assertBackupBucket('shca-default','shca-default'),
    /backup_bucket_not_independent/);
});
test('backup scope is strictly enumerated, unique, and bounded',()=>{
  assert.deepEqual(B.readConfig('[{"institutionId":"school_01","departmentId":"dept_1"}]'),
    [{institutionId:'school_01',departmentId:'dept_1'}]);
  assert.throws(()=>B.readConfig('[{"institutionId":"school_01","departmentId":"dept_1"},'+
    '{"institutionId":"school_01","departmentId":"dept_1"}]'),/duplicate_backup_scope/);
  assert.throws(()=>B.readConfig('[{"institutionId":"school_01","departmentId":"dept_1","token":"secret"}]'),
    /invalid_backup_config/);
});
test('backup seal is reproducible and alteration is detected before any restore',()=>{
  const sealed=B.sealSnapshot({...base,records});
  assert.equal(sealed.payload.schemaVersion,2);
  assert.ok('academy_department_attendance' in sealed.payload.collections);
  assert.equal(B.verifySnapshot(sealed).sha256,sealed.sha256);
  const tampered=structuredClone(sealed);
  tampered.payload.collections.academy_department_records[0].value.current.title='مزور';
  assert.throws(()=>B.verifySnapshot(tampered),/backup_integrity_failed/);
});
test('v1 department archives stay verifiable without pretending to contain attendance',()=>{
  const oldRecords=Object.fromEntries(Object.keys(B.LEGACY_COLLECTIONS)
    .map(key=>[key,structuredClone(records[key])]));
  const prior=B.sealSnapshot({...base,schemaVersion:1,records:oldRecords});
  assert.equal(B.verifySnapshot(prior).sha256,prior.sha256);
  assert.equal('academy_department_attendance' in prior.payload.collections,false);
  const downgraded=structuredClone(B.sealSnapshot({...base,records}));
  downgraded.payload.schemaVersion=1;
  assert.throws(()=>B.verifySnapshot(downgraded),/invalid_backup_collections/);
});
test('v2 backup sealing includes attendance evidence and detects malicious amendments',()=>{
  const snapshot=structuredClone(records);
  snapshot.academy_department_attendance=[{id:'att_01',value:{
    institutionId:base.institutionId,departmentId:base.departmentId,
    recordId:'att_01',revision:3,current:{entries:[
      {studentUid:'student_1',status:'present'}]}}}];
  const sealed=B.sealSnapshot({...base,records:snapshot});
  assert.equal(sealed.counts.academy_department_attendance,1);
  sealed.payload.collections.academy_department_attendance[0].value.current.entries[0]
    .status='absent';
  assert.throws(()=>B.verifySnapshot(sealed),/backup_integrity_failed/);
});
test('a backup cannot mix institutions or exceed bounded collections',()=>{
  const mixed=structuredClone(records);
  mixed.academy_department_records[0].value.institutionId='other_school';
  assert.throws(()=>B.sealSnapshot({...base,records:mixed}),/backup_scope_or_size_invalid/);
  const extra=structuredClone(records);extra.unexpected=[];
  assert.throws(()=>B.sealSnapshot({...base,records:extra}),/invalid_backup_collections/);
});
test('health alerts distinguish opt-out, failure, never-succeeded and stale backups',()=>{
  const now='2026-11-20T12:00:00Z';
  assert.equal(B.healthOfBackup(null,now,false).severity,'unconfigured');
  assert.equal(B.healthOfBackup(null,now,true).code,'backup_never_succeeded');
  assert.equal(B.healthOfBackup({status:'error',lastErrorCode:'backup_concurrent_revision'},
    now,true).code,'backup_concurrent_revision');
  assert.equal(B.healthOfBackup({status:'success',lastSuccessfulAt:'2026-11-18T08:00:00Z'},
    now,true).code,'backup_stale');
  assert.equal(B.healthOfBackup({status:'success',lastSuccessfulAt:'2026-11-19T12:00:00Z'},
    now,true).severity,'ok');
});
