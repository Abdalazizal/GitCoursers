'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {parseImport} = require('../functions/verified_records.cjs');
const input = (collection, records, extras={}) => JSON.stringify({schemaVersion:1,
  institutionId:'school_01', uid:'verifiedUser01', collection, records, ...extras});
const task = {id:'task_A', done:true};
test('trusted task record: canonical normalisation and digest', () => {
  const a = parseImport(input('verified_tasks',[task]));
  assert.equal(a.documents[0].fields.done, true);
  assert.match(a.sha256, /^[a-f0-9]{64}$/);
  assert.equal(a.sha256, parseImport(input('verified_tasks',[task])).sha256);
});
test('digests are order independent for official records', () => {
  const a = parseImport(input('verified_tasks', [task,{id:'task_B',done:false}]));
  const b = parseImport(input('verified_tasks', [{id:'task_B',done:false},task]));
  assert.equal(a.sha256,b.sha256);
});
test('canonical verified assessment and enrollment validated', () => {
  assert.equal(parseImport(input('verified_assessments',[
    {id:'exam_1',percent:92.4,status:'verified'}])).documents[0].fields.percent,92.4);
  assert.equal(parseImport(input('verified_enrollments',[
    {id:'course_1',status:'inactive'}])).documents[0].fields.status,'inactive');
});
for (const [title, body] of [
  ['duplicate record IDs', input('verified_tasks',[task,task])],
  ['invalid UID', input('verified_tasks',[task],{uid:'../../other'})],
  ['invalid institution', input('verified_tasks',[task],{institutionId:'a'})],
  ['invalid schema',input('verified_tasks',[task],{schemaVersion:2})],
  ['unknown collection',input('other_data',[task])],
  ['empty records',input('verified_tasks',[])],
  ['unknown field',input('verified_tasks',[{...task,role:'admin'}])],
  ['float task status',input('verified_tasks',[{id:'task_A',done:1}])],
  ['unverified assessment',input('verified_assessments',[
    {id:'exam1',status:'draft',percent:100}])],
  ['out of bounds score',input('verified_assessments',[
    {id:'exam1',status:'verified',percent:101}])],
  ['invalid enrollment',input('verified_enrollments',[
    {id:'course1',status:'withdrawn'}])],
  ['path traversal record ID',input('verified_tasks',[{id:'../../secret',done:true}])],
  ['unknown top-level field',input('verified_tasks',[task],{adminApproved:true})],
]) test(`reject ${title}`, () => assert.throws(() => parseImport(body)));
test('reject overly large source import',() => assert.throws(() => parseImport(' '.repeat(2*1024*1024+1)), RangeError));
test('reject more than 400 records',() => assert.throws(() => parseImport(
  input('verified_tasks',Array.from({length:401},(_,i)=>({id:`r_${i}`,done:false}))))));
