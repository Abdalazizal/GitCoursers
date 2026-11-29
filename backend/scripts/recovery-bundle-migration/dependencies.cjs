'use strict';
const M=require('../institution-recovery/manifest.cjs'),P=require('../institution-recovery/metadata.cjs'),B=require('../institution-recovery/media-match.cjs');
const {graph}=require('../../functions/institution_migration_plan/dependencies.cjs'),{order}=require('../../functions/institution_migration_plan/order.cjs');
function assess({records,entries,inst,project,types}){
 try{
  const merged=M.make(project,inst,records,types),meta=P.project(merged,inst,types),waves=order(graph(meta.data)),match=B.match({manifest:merged,inst,types,entries});
  return {valid:true,issues:meta.summary.issueCount,blocked:waves.blocked.length,waves:waves.waves.length,mediaConsistent:match.consistent,ready:meta.summary.ready&&waves.blocked.length===0&&match.consistent};
 }catch{return {valid:false,issues:null,blocked:null,waves:null,mediaConsistent:false,ready:false};}
}
module.exports={assess};
