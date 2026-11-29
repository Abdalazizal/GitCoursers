'use strict';
// Small Firestore double: collection-local scans, value cursors and transactional deletes.
function database(initial={}){
 const rows=new Map(Object.entries(initial));let serial=0,queue=Promise.resolve(),abort=false;const reads=[];
 function ref(path){return {path,id:path.split('/').at(-1),collection:name=>col(path+'/'+name),get:async()=>snap(path)};}
 function snap(path){const r=ref(path);return {...r,ref:r,exists:rows.has(path),data:()=>structuredClone(rows.get(path))};}
 function col(path){return {...query(path),doc:id=>ref(`${path}/${id??`auto_${++serial}`}`)};}
 function query(path,filters=[],orders=[],cursor=null,n=10000){
  const value=(p,k)=>k==='__name__'?p.split('/').at(-1):rows.get(p)?.[k];
  const cmp=(a,b)=>a===b?0:a<b?-1:1;
  const compare=(p,v)=>{for(let i=0;i<orders.length;i++){const [k,d]=orders[i],x=cmp(value(p,k),v[i]);if(x)return d==='desc'?-x:x;}return 0;};
  function paths(){return [...rows.keys()].filter(p=>p.startsWith(path+'/')&&!p.slice(path.length+1).includes('/')&&filters.every(([k,op,v])=>op==='=='?value(p,k)===v:op==='<='?typeof value(p,k)==='number'&&value(p,k)<=v:false)).sort((a,b)=>compare(a,orders.map(([k])=>value(b,k)))).filter(p=>!cursor||compare(p,cursor)>0).slice(0,n);}
  return {where:(k,op,v)=>query(path,[...filters,[k,op,v]],orders,cursor,n),orderBy:(k,d='asc')=>query(path,filters,[...orders,[k,d]],cursor,n),startAfter:(...c)=>query(path,filters,orders,c,n),limit:x=>query(path,filters,orders,cursor,x),get:async()=>{reads.push({path,kind:'list'});const docs=paths().map(snap);return {docs,size:docs.length};},count:()=>({get:async()=>{reads.push({path,kind:'count'});return {data:()=>({count:paths().length})};}})};
 }
 const db={collection:col,runTransaction(fn){const work=queue.then(async()=>{const writes=[];const result=await fn({get:async r=>{if(writes.length)throw Error('read_after_write');return snap(r.path);},set:(r,v)=>writes.push(['set',r.path,v]),create:(r,v)=>writes.push(['create',r.path,v]),delete:r=>writes.push(['delete',r.path])});if(abort)throw Error('abort');for(const [kind,p] of writes)if(kind==='create'&&rows.has(p))throw Error('conflict');for(const [kind,p,v] of writes)if(kind==='delete')rows.delete(p);else rows.set(p,structuredClone(v));return result;});queue=work.catch(()=>{});return work;}};
 return {db,rows,reads,abort:()=>{abort=true;}};
}
module.exports={database};
