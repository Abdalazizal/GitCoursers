'use strict';
const kinds=['text','integer','date','choice'];
function names(markdown){return new Set([...markdown.matchAll(/\{\{([^{}\n]{1,60})\}\}/g)].map(m=>m[1].trim()).filter(Boolean));}
function validValue(v){return typeof v==='string'&&v.length>=1&&v.length<=60&&v.trim()===v&&!/[{}\r\n]/.test(v);}
function rules(raw,markdown){
 if(!Array.isArray(raw)||raw.length>100)return false;
 const available=names(markdown),seen=new Set();
 for(const r of raw){if(!r||typeof r!=='object'||Array.isArray(r)||![4,5,6].includes(Object.keys(r).length)||Object.keys(r).some(k=>!['name','kind','required','options','requiredWhen','visibleWhen'].includes(k))||!Object.hasOwn(r,'name')||!Object.hasOwn(r,'kind')||!Object.hasOwn(r,'required')||!Object.hasOwn(r,'options')||!available.has(r.name)||seen.has(r.name)||!kinds.includes(r.kind)||typeof r.required!=='boolean'||!Array.isArray(r.options)||r.options.length>20||r.options.some(v=>!validValue(v))||new Set(r.options).size!==r.options.length||((r.kind==='choice')!==(r.options.length>0)))return false;seen.add(r.name);}
 const byName=new Map(raw.map(r=>[r.name,r]));
 const C=require('./template_conditions.cjs');
 for(const r of raw){
  if(Object.hasOwn(r,'requiredWhen')&&!C.validCondition(r.requiredWhen,r,byName,validValue))return false;
  if(Object.hasOwn(r,'visibleWhen')&&!C.validCondition(r.visibleWhen,r,byName,validValue,{visibility:true}))return false;
 }
 try{require('./template_dependencies.cjs').order(raw);}catch{return false;}
 return true;
}
module.exports={rules,names};
