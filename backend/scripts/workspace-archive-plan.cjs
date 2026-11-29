'use strict';
const C=require('./workspace-archive-contract.cjs');
// Never delete target-only rows. Unknown sections are displayed, not silently ignored.
function preview(current,source){const a=C.parse(current).collections,b=C.parse(source).collections,sections=[];
 for(const key of [...new Set([...Object.keys(a),...Object.keys(b)])].sort()){
  const l=new Map((a[key]??[]).map(r=>[r.id,r])),r=new Map((b[key]??[]).map(r=>[r.id,r]));let added=0,retained=0,same=0,conflicts=0;
  for(const id of new Set([...l.keys(),...r.keys()])){if(!l.has(id))added++;else if(!r.has(id))retained++;else if(JSON.stringify(C.canonical(l.get(id)))===JSON.stringify(C.canonical(r.get(id))))same++;else conflicts++;}
  sections.push({key,added,retained,same,conflicts});
 }
 return {sections,totals:Object.fromEntries(['added','retained','same','conflicts'].map(k=>[k,sections.reduce((n,row)=>n+row[k],0)]))};
}
function merge(current,source,choice='reject'){if(!['reject','local','source'].includes(choice))throw Error('invalid_merge_choice');const p=preview(current,source);if(choice==='reject'&&p.totals.conflicts)throw Error('unresolved_conflicts');const a=C.parse(current).collections,b=C.parse(source).collections,collections=Object.create(null);for(const {key} of p.sections){const rows=new Map((a[key]??[]).map(r=>[r.id,r]));for(const r of b[key]??[])if(!rows.has(r.id)||choice==='source')rows.set(r.id,r);collections[key]=[...rows.values()];}const result=JSON.stringify({schemaVersion:3,exportedAt:new Date().toISOString(),collections});C.parse(result);return result;}
module.exports={preview,merge};
