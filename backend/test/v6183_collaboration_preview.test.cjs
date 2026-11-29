'use strict';
const {test}=require('node:test'),a=require('node:assert/strict');
const P=require('../functions/knowledge_collaboration_preview.cjs');
const L=require('../functions/knowledge_collaboration_logic.cjs');
const T=require('../functions/knowledge_sync_transactions.cjs');
const {database}=require('./helpers/administrative_registry_db.cjs');
const path='knowledge_collaboration/doc',base=L.create({recipient:'b',role:'edit',title:'title',markdown:'a\nb\nc'},'a');
function run(f,patch={}){return P.preview({db:f.db,ref:f.db.collection('knowledge_collaboration').doc('doc'),uid:'b',data:{expectedRevision:1,title:'title',markdown:'a\nb\nC'},...patch});}
async function changed(){const f=database({[path]:base});await T.editShare({db:f.db,ref:f.db.collection('knowledge_collaboration').doc('doc'),uid:'a',data:{expectedRevision:1,title:'title',markdown:'A\nb\nc'},timestamp:()=>1});return f;}
test('preview merges disjoint edits but makes no writes',async()=>{const f=await changed(),before=structuredClone(f.rows);const p=await run(f);a.equal(p.status,'ready');a.equal(p.currentRevision,2);a.equal(p.proposed.markdown,'A\nb\nC');a.equal(p.merged,true);a.deepEqual(f.rows,before);});
test('overlapping edit returns conflict without leaking or modifying document',async()=>{const f=await changed(),before=structuredClone(f.rows);const p=await run(f,{data:{expectedRevision:1,title:'title',markdown:'B\nb\nc'}});a.deepEqual(p,{status:'conflict',currentRevision:2});a.deepEqual(f.rows,before);});
test('view-only, outsider and revoked shares denied',async()=>{for(const [row,uid] of [[{...base,role:'read'},'b'],[base,'other'],[{...base,revoked:true},'a']]){const f=database({[path]:row});await a.rejects(run(f,{uid}),/denied/);}});
test('future or invalid revision denied; missing history blocks merge',async()=>{const f=await changed();for(const r of [0,3,1.5])await a.rejects(run(f,{data:{expectedRevision:r,title:'t',markdown:'text'}}),/invalid|conflict/);f.rows.delete(path+'/history/1');a.equal((await run(f)).status,'conflict');});
test('same content preview is idempotent and read-only',async()=>{const f=database({[path]:base});const p=await run(f,{data:{expectedRevision:1,title:base.title,markdown:base.markdown}});a.equal(p.unchanged,true);a.equal(p.proposed.revision,1);a.equal(f.rows.size,1);});
test('invalid ID cannot become a reserved Firestore document or a path',()=>{for(const x of ['','/x','..','.','__x__',' x','x\u0000','x\u007f'])a.throws(()=>L.identifier(x),/invalid/);a.equal(L.identifier('abc-123'),'abc-123');});
test('preview cannot authorize a subsequent revoked write',async()=>{const f=database({[path]:base});a.equal((await run(f)).status,'ready');f.rows.set(path,{...base,revoked:true});await a.rejects(T.editShare({db:f.db,ref:f.db.collection('knowledge_collaboration').doc('doc'),uid:'b',data:{expectedRevision:1,title:'title',markdown:'X'},timestamp:()=>1}),/denied/);});
