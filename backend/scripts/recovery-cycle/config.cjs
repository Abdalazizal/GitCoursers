'use strict';
const fs=require('node:fs'),path=require('node:path');
const M=require('../institution-recovery/manifest.cjs'),C=require('../../functions/institution_readiness/contract.cjs'),P=require('../recovery-replica/paths.cjs'),I=require('../recovery-inventory/contract.cjs'),IO=require('../workspace-archive-io.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
const keys=['version','institutionId','sourceProject','primaryDirectory','replicaDirectory','reportDirectory','keep','days'];
function config(raw){
 if(!C.exact(raw,keys)||raw.version!==1)throw Error('recovery_cycle_invalid_config');
 const inst=C.institution(raw.institutionId),source=M.project(raw.sourceProject);I.policy(raw.keep,raw.days);
 for(const k of ['primaryDirectory','replicaDirectory','reportDirectory'])if(typeof raw[k]!=='string'||raw[k].length>1024||!path.isAbsolute(raw[k])||raw[k].includes('\0'))throw Error('recovery_cycle_invalid_path');
 const {from:primaryDirectory,to:replicaDirectory}=P.roots(raw.primaryDirectory,raw.replicaDirectory);
 const {to:reportDirectory}=P.roots(primaryDirectory,raw.reportDirectory);P.roots(replicaDirectory,reportDirectory);
 // Each directory is pre-created by the infrastructure operator. Canonical paths
 // are included in approval; moving a configured directory invalidates it.
 return {version:1,institutionId:inst,sourceProject:source,primaryDirectory,replicaDirectory,reportDirectory,keep:raw.keep,days:raw.days};
}
function load(file){return config(JSON.parse(IO.read(file,16384)));}
function preview(raw){const c=config(raw);return {scope:'academic_recovery_cycle_config',config:c,approval:digest(c),deletes:false};}
function approved(raw,approval){const p=preview(raw);if(typeof approval!=='string'||p.approval!==approval)throw Error('recovery_cycle_stale_approval');return p;}
module.exports={config,load,preview,approved};
