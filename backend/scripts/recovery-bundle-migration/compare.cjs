'use strict';
const {digest}=require('../../functions/institution_readiness/digest.cjs');
const {sections}=require('../../functions/institution_readiness/registry.cjs');
function empty(){return {add:0,match:0,conflict:0,retain:0};}
function classify(source,target,key,equal,bySection){
 const index=new Map(target.map(r=>[key(r),r])),union=new Map(index),counts=empty();
 function count(kind,row){counts[kind]++;if(bySection)bySection[row.section][kind]++;}
 for(const r of source){const k=key(r),old=index.get(k);if(!old){union.set(k,r);count('add',r);}else{count(equal(old,r)?'match':'conflict',r);index.delete(k);}}
 for(const r of index.values())count('retain',r);
 return {counts,union:[...union.values()]};
}
function records(a,b){const breakdown=Object.fromEntries(Object.keys(sections).map(s=>[s,empty()]));const result=classify(a,b,r=>`${r.section}/${r.id}`,(x,y)=>digest(x)===digest(y),breakdown);return {...result,breakdown};}
function media(a,b){return classify(a,b,r=>`${r.lessonId}/${r.id}`,(x,y)=>x.sha256===y.sha256&&x.sizeBytes===y.sizeBytes);}
module.exports={records,media};
