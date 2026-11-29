'use strict';
const MAX_PLAIN=40*1024*1024,MAX_FILE=56*1024*1024,MAX_ROWS=20000;
const LEGACY=new Set(['stage3_planner_settings','stage3_dashboard_settings']);
const isObject=v=>v!==null&&typeof v==='object'&&!Array.isArray(v);
const badKey=k=>['__proto__','prototype','constructor'].includes(k)||!k.trim()||/[\x00-\x1f\x7f]/.test(k);
function canonical(v,depth=0){
 if(depth>64)throw Error('invalid_depth');
 if(Array.isArray(v))return v.map(x=>canonical(x,depth+1));
 if(isObject(v))return Object.fromEntries(Object.keys(v).sort().map(k=>{if(badKey(k))throw Error('invalid_key');return [k,canonical(v[k],depth+1)];}));
 if(v===null||typeof v==='string'||typeof v==='boolean'||typeof v==='number'&&Number.isFinite(v))return v;
 throw Error('invalid_value');
}
function parse(raw){
 if(typeof raw!=='string'||Buffer.byteLength(raw)>MAX_PLAIN)throw Error('archive_size');
 const v=JSON.parse(raw);if(!isObject(v)||v.schemaVersion!==3||!isObject(v.collections)||Object.keys(v.collections).length>2000)throw Error('invalid_workspace_schema');
 const sections=Object.create(null);
 for(const [k,rows] of Object.entries(v.collections)){
  if(badKey(k)||!Array.isArray(rows)||rows.length>MAX_ROWS||LEGACY.has(k)&&rows.length>1)throw Error('invalid_section');
  const ids=new Set();sections[k]=rows.map(row=>{
   if(!isObject(row))throw Error('invalid_record');
   const r=canonical(row);if(LEGACY.has(k)&&r.id==null)r.id='settings';
   if(typeof r.id!=='string'||!r.id.trim()||ids.has(r.id)||Object.hasOwn(r,'title')&&typeof r.title!=='string')throw Error('invalid_record_id');
   ids.add(r.id);return r;
  });
 }
 return {schemaVersion:3,collections:sections};
}
function account(value){if(value!==null&&(typeof value!=='string'||!value||value.length>128||/[\x00-\x1f\x7f]/.test(value)))throw Error('invalid_account');return value;}
module.exports={MAX_PLAIN,MAX_FILE,MAX_ROWS,parse,canonical,account};
