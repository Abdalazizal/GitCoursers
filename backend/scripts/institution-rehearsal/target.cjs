'use strict';
const {sections}=require('../../functions/institution_readiness/registry.cjs');
const M=require('../institution-recovery/manifest.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs'),{MAX_RECORDS}=require('./plan.cjs');
const key=r=>`${r.section}/${r.id}`;
async function inspect(tx,root,inst,types){const found=[];for(const [section,config] of Object.entries(sections)){
 const q=root.collection(config.collection).orderBy('__name__').limit(MAX_RECORDS+1);const page=await tx.get(q);if(found.length+page.size>MAX_RECORDS)throw Error('recovery_rehearsal_target_limit');for(const d of page.docs)found.push(M.row(section,d.id,d.data(),inst,types));}
 return found;}
function exact(found,expected){const map=new Map(expected.map(r=>[key(r),digest(r)]));if(found.length!==map.size)return false;for(const row of found){const k=key(row);if(map.get(k)!==digest(row))return false;map.delete(k);}return map.size===0;}
function header(m,target,fingerprint){return {shcaRecoveryRehearsal:true,institutionId:m.institutionId,sourceProject:m.sourceProject,targetProject:target,fingerprint};}
function headerMatches(value,expected){return !!value&&Object.keys(value).length===Object.keys(expected).length&&Object.keys(expected).every(k=>value[k]===expected[k]);}
module.exports={inspect,exact,header,headerMatches,key};
