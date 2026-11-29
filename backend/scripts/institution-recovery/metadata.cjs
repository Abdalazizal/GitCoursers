'use strict';
const M=require('./manifest.cjs'),V=require('./values.cjs'),{sections}=require('../../functions/institution_readiness/registry.cjs'),{audit}=require('../../functions/institution_readiness/audit.cjs');
function project(m,inst,types){M.validate(m,inst,types);const data=Object.fromEntries(Object.keys(sections).map(k=>[k,[]])),invalid=[];for(const r of m.records){try{data[r.section].push(sections[r.section].project(r.id,V.decode(r.value,types),inst));}catch{invalid.push({section:r.section,id:r.id});}}return {schema:1,institutionId:inst,data,invalid,summary:audit(data,invalid)};}
module.exports={project};
