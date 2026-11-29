'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),P=require('../recovery-replica/paths.cjs'),C=require('../../functions/institution_readiness/contract.cjs'),M=require('../institution-recovery/manifest.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
const keys=['version','institutionId','sourceProject','bucket','workDirectory','primaryDirectory','replicaDirectory','reportDirectory'];
function normalize(raw){
 if(!C.exact(raw,keys)||raw.version!==1)throw Error('recovery_bundle_cycle_invalid_config');
 const institutionId=C.institution(raw.institutionId),sourceProject=M.project(raw.sourceProject);
 if(![`${sourceProject}.appspot.com`,`${sourceProject}.firebasestorage.app`].includes(raw.bucket))throw Error('recovery_bundle_cycle_invalid_bucket');
 const dirs=['workDirectory','primaryDirectory','replicaDirectory','reportDirectory'];
 const result={version:1,institutionId,sourceProject,bucket:raw.bucket};
 for(const k of dirs){const v=raw[k];if(typeof v!=='string'||v.length>1024||v.includes('\0')||!path.isAbsolute(v))throw Error('recovery_bundle_cycle_invalid_path');result[k]=IO.root(v);}
 for(let i=0;i<dirs.length;i++)for(let j=i+1;j<dirs.length;j++)P.roots(result[dirs[i]],result[dirs[j]]);
 return result;
}
function preview(raw){const config=normalize(raw);return {scope:'academic_media_bundle_cycle_config_v1',config,approval:digest(config),deletes:0};}
function load(file){return normalize(JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(IO.read(path.dirname(path.resolve(file)),path.basename(file),16384))));}
function approved(raw,approval){const p=preview(raw);if(p.approval!==approval)throw Error('recovery_bundle_cycle_stale_approval');return p;}
module.exports={normalize,preview,load,approved};
