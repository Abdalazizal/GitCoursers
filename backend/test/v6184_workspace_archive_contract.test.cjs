'use strict';
const {test}=require('node:test'),a=require('node:assert/strict'),C=require('../scripts/workspace-archive-contract.cjs');
const raw=collections=>JSON.stringify({schemaVersion:3,collections});
test('preserves Arabic, booleans and nested fields',()=>{const rows=[{id:'x',title:'آفاق',nested:{z:true,a:1}}];a.deepEqual(C.parse(raw({notes:rows})).collections.notes,rows);});
test('rejects duplicate, missing, and blank identifiers',()=>{for(const rows of [[{id:'x'},{id:'x'}],[{}],[{id:' '}]])a.throws(()=>C.parse(raw({notes:rows})),/record_id/);});
test('legacy singleton gets deterministic id',()=>{a.equal(C.parse(raw({stage3_planner_settings:[{title:'old'}]})).collections.stage3_planner_settings[0].id,'settings');a.throws(()=>C.parse(raw({stage3_planner_settings:[{},{}]})),/section/);});
test('invalid schemas, malformed sections, invalid title and unsafe keys fail',()=>{for(const v of ['{}','{"schemaVersion":2,"collections":{}}',raw({notes:null}),raw({notes:[{id:'x',title:2}]}),'{"schemaVersion":3,"collections":{"__proto__":[]}}', '{"schemaVersion":3,"collections":{"notes":[{"id":"x","__proto__":{}}]}}'])a.throws(()=>C.parse(v));});
test('account identity must be explicit',()=>{a.equal(C.account(null),null);a.equal(C.account('student'), 'student');for(const v of [undefined,'','bad\n',123])a.throws(()=>C.account(v));});
