'use strict';
const MAX_GROUP_DEPTH=3,MAX_GROUP_TERMS=5,MAX_ATOMS=12;
// Only bounded equality expressions; no arbitrary code or conditional triggers.
function terms(raw){
 const atoms=[],seen=new Set();
 function visit(node,depth){
  if(!node||typeof node!=='object'||Array.isArray(node)||Object.keys(node).length!==2)return false;
  if(Object.hasOwn(node,'field')&&Object.hasOwn(node,'equals')){
   if(typeof node.field!=='string'||seen.has(node.field)||atoms.length>=MAX_ATOMS)return false;
   seen.add(node.field);atoms.push(node);return true;
  }
  return depth<MAX_GROUP_DEPTH&&['all','any'].includes(node.mode)&&Array.isArray(node.terms)&&node.terms.length>=2&&node.terms.length<=MAX_GROUP_TERMS&&node.terms.every(child=>visit(child,depth+1));
 }
 return visit(raw,0)?atoms:null;
}
function validCondition(raw,rule,byName,validValue,{visibility=false}={}){
 const list=terms(raw);if(!list||(!visibility&&rule.required))return false;
 for(const c of list){
  if(!validValue(c.field)||!validValue(c.equals)||c.field===rule.name)return false;
  const source=byName.get(c.field);
  if(!source||source.kind!=='choice'||!source.options.includes(c.equals))return false;
 }
 return true;
}
module.exports={terms,validCondition,MAX_GROUP_DEPTH,MAX_GROUP_TERMS,MAX_ATOMS};
