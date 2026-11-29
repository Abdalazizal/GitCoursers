'use strict';
const {test}=require('node:test'),a=require('node:assert/strict');
const T=require('../functions/knowledge_sync_transactions.cjs');
const L=require('../functions/knowledge_collaboration_logic.cjs');
const {database}=require('./helpers/administrative_registry_db.cjs');
const sharePath='knowledge_collaboration/doc',prefPath='knowledge_private_preferences/u';
const base=L.create({recipient:'b',role:'edit',title:'t',markdown:'a\nb\nc'},'a');
const payload=ids=>JSON.stringify({format:'knowledge_preferences_v1',templates:ids.map(id=>({id,title:id,markdown:'text',version:1,changeLog:[]})),view:null});
const stamp=()=>123;
function share(f,uid,expectedRevision,markdown){return T.editShare({db:f.db,ref:f.db.collection('knowledge_collaboration').doc('doc'),uid,data:{title:'t',expectedRevision,markdown},timestamp:stamp});}
function pref(f,expectedRevision,ids){return T.mergePreferences({db:f.db,ref:f.db.collection('knowledge_private_preferences').doc('u'),data:{expectedRevision,payload:payload(ids)},timestamp:stamp});}
test('concurrent independent share edits commit both changes and archive exact revisions',async()=>{const f=database({[sharePath]:base});const [x,y]=await Promise.all([share(f,'a',1,'A\nb\nc'),share(f,'b',1,'a\nb\nC')]);a.equal(x.revision,2);a.equal(y.markdown,'A\nb\nC');a.equal(y.revision,3);a.equal(f.rows.get(sharePath+'/history/1').markdown,base.markdown);a.equal(f.rows.get(sharePath+'/history/2').markdown,'A\nb\nc');});
test('share conflict never archives or replaces content',async()=>{const f=database({[sharePath]:base});await share(f,'a',1,'A');const before=structuredClone(f.rows);await a.rejects(share(f,'b',1,'B'),/conflict/);a.deepEqual(f.rows,before);});
test('retry of committed share does not write timestamp or history',async()=>{const f=database({[sharePath]:base});await share(f,'a',1,'A');const before=structuredClone(f.rows);const retry=await share(f,'a',1,'A');a.equal(retry.unchanged,true);a.deepEqual(f.rows,before);});
test('transaction abort leaves both share and history unchanged',async()=>{const f=database({[sharePath]:base});f.abort();await a.rejects(share(f,'a',1,'A'),/abort/);a.equal(f.rows.size,1);a.deepEqual(f.rows.get(sharePath),base);});
test('preference union archives current row and preserves both templates',async()=>{const f=database({[prefPath]:{revision:1,payload:payload(['a'])}});const r=await pref(f,1,['b']);a.equal(r.revision,2);a.equal(JSON.parse(r.payload).templates.length,2);a.equal(f.rows.get(prefPath+'/history/1').payload,payload(['a']));});
test('preference concurrent stale writer fails closed',async()=>{const f=database({[prefPath]:{revision:1,payload:payload(['a'])}});await pref(f,1,['b']);const before=structuredClone(f.rows);await a.rejects(pref(f,1,['c']),/conflict/);a.deepEqual(f.rows,before);});
test('identical union is idempotent and does not create history',async()=>{const f=database({[prefPath]:{revision:1,payload:payload(['a'])}});const before=structuredClone(f.rows);a.equal((await pref(f,1,['a'])).unchanged,true);a.deepEqual(f.rows,before);});
test('initial preferences are account-local',async()=>{const f=database({'knowledge_private_preferences/other':{revision:1,payload:payload(['x'])}});const r=await pref(f,0,['a']);a.equal(r.revision,1);a.deepEqual(JSON.parse(r.payload).templates.map(t=>t.id),['a']);a.equal(f.rows.get('knowledge_private_preferences/other').payload,payload(['x']));});
test('preference transaction abort does not leave a partial history row',async()=>{const f=database({[prefPath]:{revision:1,payload:payload(['a'])}});f.abort();await a.rejects(pref(f,1,['b']),/abort/);a.equal(f.rows.size,1);a.equal(f.rows.get(prefPath).revision,1);});
