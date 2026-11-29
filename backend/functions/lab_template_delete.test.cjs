const {test}=require('node:test');const a=require('node:assert/strict');const {deleteTemplate}=require('./lab_template_delete.cjs');
function mock(owner,n){const writes=[];const ref={collection:()=>({limit:x=>({x})})};const tx={get:async q=>q===ref?{exists:!!owner,data:()=>({owner})}:{size:n,docs:Array.from({length:n},(_,i)=>({ref:i}))},delete:r=>writes.push(r)};return {ref,writes,db:{runTransaction:f=>f(tx)}};}
test('deletes versions and parent',async()=>{const m=mock('u',3);a.deepEqual(await deleteTemplate(m.db,m.ref,'u'),{ok:true});a.equal(m.writes.length,4);a.equal(m.writes[3],m.ref)});
test('rejects foreign owner',async()=>{const m=mock('v',2);await a.rejects(deleteTemplate(m.db,m.ref,'u'),/denied/);a.equal(m.writes.length,0)});
test('oversized archive remains intact',async()=>{const m=mock('u',401);await a.rejects(deleteTemplate(m.db,m.ref,'u'),/limit/);a.equal(m.writes.length,0)});
