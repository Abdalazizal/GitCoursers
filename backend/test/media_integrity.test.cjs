'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {planMediaReconciliation} = require('../functions/media_integrity.cjs');
const id = 'm_0123456789ABCDEFGHIJKL';
const metadata = {id, ownerUid:'u1', mimeType:'video/mp4',sha256:'a'.repeat(64), size:1024};
test('media matching inventory produces zero warnings and mutations', () => {
  const result = planMediaReconciliation('u1',[metadata],[metadata]);
  assert.deepEqual(result.warnings,[]); assert.equal(result.mutations,0);
});
test('metadata missing binary is reported but never deleted', () => {
  const r = planMediaReconciliation('u1',[metadata],[]);
  assert.deepEqual(r.warnings,[{type:'missing_storage_object',id}]);
  assert.equal(r.mutations,0);
});
test('unindexed cloud binary is reported and not made public', () => {
  const r = planMediaReconciliation('u1',[],[metadata]);
  assert.deepEqual(r.warnings,[{type:'orphan_storage_object',id}]);
});
test('tampered owner, hash or MIME are flagged', () => {
  for (const item of [{ownerUid:'u2'},{sha256:'b'.repeat(64)},{mimeType:'text/html'},{size:2048}]) {
    const r = planMediaReconciliation('u1',[metadata],[{...metadata,...item}]);
    assert.equal(r.warnings[0].type, item.mimeType === 'text/html' ? 'invalid_object_fields' : item.ownerUid === 'u2' ? 'invalid_object_fields' : 'integrity_mismatch');
  }
});
test('invalid or duplicate ID is reported',() => {
  const r = planMediaReconciliation('u1',[metadata,{...metadata}], [{...metadata,id:'../../danger'}]);
  assert.equal(r.warnings.length,3);
});
test('reject unsafe project paths and truncated inventory',() => {
  assert.throws(() => planMediaReconciliation('../',[],[]));
  assert.throws(() => planMediaReconciliation('u1',Array(501).fill(metadata),[]),RangeError);
});

test('rejects forged or malformed metadata without silently trusting the object', () => {
  for (const item of [
    {...metadata,ownerUid:'other'}, {...metadata,sha256:'x'.repeat(64)},
    {...metadata,size:-1}, {...metadata,mimeType:'text/html'},
    {...metadata,size:1.5},
  ]) {
    const result = planMediaReconciliation('u1',[item],[metadata]);
    assert.equal(result.warnings[0].type,'invalid_metadata_fields');
    assert.equal(result.mutations,0);
  }
});
test('rejects nested storage paths and forged object metadata', () => {
  const nested = {...metadata,id:`nested/${id}`};
  assert.equal(planMediaReconciliation('u1',[metadata],[nested]).warnings[0].type,'invalid_object_id');
  const forged = {...metadata,ownerUid:'other'};
  assert.equal(planMediaReconciliation('u1',[metadata],[forged]).warnings[0].type,'invalid_object_fields');
});
test('rejects unsupported MIME and invalid object sizes', () => {
  for (const item of [{mimeType:'application/javascript'},{size:0},{size:Infinity}]) {
    const result = planMediaReconciliation('u1',[metadata],[{...metadata,...item}]);
    assert.equal(result.warnings[0].type,'invalid_object_fields');
  }
});
