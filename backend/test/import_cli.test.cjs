'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {run} = require('../scripts/import-verified-records.cjs');
const file = path.join(os.tmpdir(), `shca_verified_import_${process.pid}.json`);
fs.writeFileSync(file, JSON.stringify({schemaVersion:1,institutionId:'school01',
  uid:'student1',collection:'verified_tasks',records:[{id:'t_1',done:true}]}));
test('dry run validates official data without importing and without SDK', async () => {
  await assert.doesNotReject(run([file],{}));
});
test('fail closed: apply requires reviewed digest and approved ticket', async () => {
  await assert.rejects(run([file,'--apply','--project=demo-shca','--sha256=bad'],
    {GOOGLE_CLOUD_PROJECT:'demo-shca',SHCA_VERIFIED_IMPORT_APPROVED:'SHCA-TEST-2026-0001'}));
});
test('fail closed: mismatched Firebase project is not accepted', async () => {
  await assert.rejects(run([file,'--apply','--project=prod-shca','--sha256='+'f'.repeat(64)],
    {GOOGLE_CLOUD_PROJECT:'wrong-prod',SHCA_VERIFIED_IMPORT_APPROVED:'SHCA-TEST-2026-0001'}));
});
test('fail closed: no valid official file', async () => {
  await assert.rejects(run(['/nonexistent.json'],{}));
});
