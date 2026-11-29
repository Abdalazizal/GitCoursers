'use strict';
const {terms}=require('./template_conditions.cjs');
const MAX_DEPTH=16;
// Prerequisites before dependents. A depth cap is checked on every path,
// including paths that converge on a previously visited prerequisite.
function order(rules){
 const byName=new Map(rules.map(r=>[r.name,r])),visiting=new Set(),depths=new Map(),ordered=[];
 if(byName.size!==rules.length||rules.length>100)throw Error('template_dependency_invalid');
 function visit(name){
  if(visiting.has(name)||!byName.has(name))throw Error('template_dependency_cycle_or_missing');
  if(depths.has(name))return depths.get(name);
  visiting.add(name);let depth=0;const rule=byName.get(name);
  for(const key of ['visibleWhen','requiredWhen'])if(Object.hasOwn(rule,key)){
   const atoms=terms(rule[key]);if(!atoms)throw Error('template_dependency_expression');
   for(const atom of atoms)depth=Math.max(depth,1+visit(atom.field));
  }
  if(depth>MAX_DEPTH)throw Error('template_dependency_depth');
  visiting.delete(name);depths.set(name,depth);ordered.push(rule);return depth;
 }
 for(const name of byName.keys())visit(name);
 return ordered;
}
// Used by validation and diagnostics; a hidden value never drives a later field.
function evaluate(rules,values){
 const effective=new Map(Object.entries(values)),hidden=[],required=[];
 function matches(c){return c.mode==='all'?c.terms.every(matches):c.mode==='any'?c.terms.some(matches):typeof effective.get(c.field)==='string'&&effective.get(c.field).trim()===c.equals;}
 for(const r of order(rules)){
  if(r.visibleWhen&&!matches(r.visibleWhen)){effective.delete(r.name);hidden.push(r.name);continue;}
  if(r.required||r.requiredWhen&&matches(r.requiredWhen))required.push(r.name);
 }
 return {values:Object.fromEntries(effective),hidden,required};
}
module.exports={order,evaluate,MAX_DEPTH};
