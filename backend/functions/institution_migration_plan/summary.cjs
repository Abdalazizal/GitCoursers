'use strict';
const {graph}=require('./dependencies.cjs'),{order}=require('./order.cjs');
// Only counts leave the graph; no further record identifiers are exposed.
function summarize(data){try{const nodes=graph(data),result=order(nodes),waves=result.waves.map(w=>{const counts={};for(const k of w){const section=nodes.get(k).section;counts[section]=(counts[section]||0)+1;}return {count:w.length,sections:counts};});return {available:true,records:nodes.size,stageCount:waves.length,ordered:result.waves.reduce((n,w)=>n+w.length,0),blocked:result.blocked.length,missingReferences:Object.keys(result.missing).length,stages:waves.slice(0,20),truncated:waves.length>20,scope:'metadata_only'};}catch(e){if(e.message==='migration_duplicate_week_identity')return {available:false,reason:'duplicate_week_identity',scope:'metadata_only'};throw e;}}
module.exports={summarize};
