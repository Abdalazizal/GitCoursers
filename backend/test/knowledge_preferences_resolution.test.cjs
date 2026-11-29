'use strict';
const {test}=require('node:test'),a=require('node:assert/strict');
const R=require('../functions/knowledge_preferences_resolution.cjs');
const T=require('../functions/knowledge_sync_transactions.cjs');
const {database}=require('./helpers/administrative_registry_db.cjs');
const row=(id,markdown='text')=>({id,title:id,markdown,version:1,changeLog:[]});
const p=(templates=[],view=null)=>JSON.stringify({format:'knowledge_preferences_v1',templates,view});
const current={revision:1,payload:p([row('a','cloud'),row('c')],'remote')};
const request=(templates=[row('a','local'),row('b')],viewChoice='remote',expectedRevision=1)=>({expectedRevision,payload:p(templates,'local'),viewChoice});
const output=r=>JSON.parse(r.payload);
test('keep-both preserves complete conflicting rows, including metadata',()=>{
 const original={...row('a','local'),description:'description',archived:true,changeLog:[{at:'date',action:'edit'}]};
 const r=R.plan(current,request([original,row('b')]));const copy=r.summary.copies[0];
 a.equal(copy.originalId,'a');a.match(copy.copyId,/^conflict_[a-f0-9]{64}$/);
 a.deepEqual(output(r).templates.find(t=>t.id===copy.copyId),{...original,id:copy.copyId});
 a.deepEqual(output(r).templates.find(t=>t.id==='a'),row('a','cloud'));
 a.equal(output(r).templates.length,4);a.equal(r.summary.localOnly,1);a.equal(r.summary.remoteOnly,1);
});
test('plan is deterministic and retries after remote commit reuse the exact clone',()=>{
 const x=R.plan(current,request()),y=R.plan(current,request());a.deepEqual(x,y);
 const retry=R.plan({revision:2,payload:x.payload},request(undefined,'remote',2));
 a.equal(retry.unchanged,true);a.equal(output(retry).templates.length,4);
});
test('same row with reordered JSON keys has same identity',()=>{
 const x=R.plan(current,request([row('a','local')]));
 const reordered=Object.fromEntries(Object.entries(row('a','local')).reverse());
 const y=R.plan(current,request([reordered]));a.equal(x.token,y.token);
 a.equal(x.summary.copies[0].copyId,y.summary.copies[0].copyId);
});
test('view can be explicitly selected and first sync keeps local view',()=>{
 a.equal(output(R.plan(current,request())).view,'remote');
 a.equal(output(R.plan(current,request(undefined,'local'))).view,'local');
 a.equal(output(R.plan(null,request(undefined,'remote',0))).view,'local');
 a.throws(()=>R.plan(current,request(undefined,'invalid')),/invalid/);
});
test('stale preview and changed local input or view fail closed',()=>{
 const token=R.plan(current,request()).token;
 a.throws(()=>R.commitPlan({...current,revision:2},{...request(),token}),/conflict/);
 a.throws(()=>R.commitPlan(current,{...request([row('a','changed')]),token}),/conflict/);
 a.throws(()=>R.commitPlan(current,{...request(undefined,'local'),token}),/conflict/);
 a.throws(()=>R.commitPlan(current,request()),/invalid/);
});
test('occupied derived identity never overwrites data',()=>{
 const id=R.plan(current,request()).summary.copies[0].copyId;
 a.throws(()=>R.plan(current,request([row('a','local'),row(id,'occupied')])),/conflict/);
 a.throws(()=>R.plan({...current,payload:p([row('a','cloud'),row(id,'occupied')])},request()),/conflict/);
});
test('combined cap fails before any persistence',()=>{
 const c={revision:1,payload:p(Array.from({length:300},(_,i)=>row('a'+i)))};
 a.throws(()=>R.plan(c,request([row('extra')])),/invalid/);
});
test('combined byte cap fails before persistence',()=>{
 const rows=Array.from({length:5},(_,i)=>row('r'+i,'x'.repeat(90000)));
 const c={revision:1,payload:p(rows)};
 a.throws(()=>R.plan(c,request([row('extra','x'.repeat(90000))])),/invalid/);
});
const path='knowledge_private_preferences/u',other='knowledge_private_preferences/other';
function commit(f,data){return T.resolvePreferences({db:f.db,ref:f.db.collection('knowledge_private_preferences').doc('u'),data,timestamp:()=>123});}
test('preview is read-only, commit archives exactly and preserves account isolation',async()=>{
 const f=database({[path]:current,[other]:current});const token=R.plan(current,request()).token;
 a.equal(f.rows.size,2);const r=await commit(f,{...request(),token});
 a.equal(r.revision,2);a.deepEqual(f.rows.get(path+'/history/1'),current);a.deepEqual(f.rows.get(other),current);
});
test('concurrent commits with same preview only commit once',async()=>{
 const f=database({[path]:current});const data={...request(),token:R.plan(current,request()).token};
 const result=await Promise.allSettled([commit(f,data),commit(f,data)]);
 a.equal(result.filter(r=>r.status==='fulfilled').length,1);a.equal(f.rows.get(path).revision,2);a.equal(f.rows.size,2);
});
test('aborted transaction leaves history and current intact',async()=>{
 const f=database({[path]:current});f.abort();await a.rejects(commit(f,{...request(),token:R.plan(current,request()).token}),/abort/);
 a.equal(f.rows.size,1);a.deepEqual(f.rows.get(path),current);
});
test('repreview after lost response performs no additional write',async()=>{
 const f=database({[path]:current});await commit(f,{...request(),token:R.plan(current,request()).token});
 const old=structuredClone(f.rows),data=request(undefined,'remote',2);
 const result=await commit(f,{...data,token:R.plan(f.rows.get(path),data).token});
 a.equal(result.unchanged,true);a.deepEqual(f.rows,old);
});
