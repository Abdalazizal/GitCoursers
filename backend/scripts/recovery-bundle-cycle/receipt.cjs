'use strict';
const C=require('../../functions/institution_readiness/contract.cjs'),M=require('../institution-recovery/manifest.cjs'),path=require('node:path'),IO=require('../institution-media-backup/io.cjs');
const stages=['snapshot','media','primary','replica','complete'],sha=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
function validate(r,inst,source){
 if(!C.exact(r,['scope','institutionId','sourceProject','runId','approval','startedAt','finishedAt','stage','status','fingerprint','bundleDigest','records','assets','bytes','remoteWrites','deleted'])||r.scope!=='academic_media_bundle_cycle_v1'||r.institutionId!==C.institution(inst)||r.sourceProject!==M.project(source)||typeof r.runId!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(r.runId)||!sha(r.approval)||!stages.includes(r.stage)||!['verified','failed'].includes(r.status)||r.remoteWrites!==0||r.deleted!==0)throw Error('recovery_bundle_cycle_invalid_report');
 for(const k of ['startedAt','finishedAt'])if(typeof r[k]!=='string'||!Number.isFinite(Date.parse(r[k]))||new Date(r[k]).toISOString()!==r[k])throw Error('recovery_bundle_cycle_invalid_report');
 if(Date.parse(r.finishedAt)<Date.parse(r.startedAt)||(r.status==='verified')!==(r.stage==='complete'))throw Error('recovery_bundle_cycle_invalid_report');
 const index=stages.indexOf(r.stage),count=(v,min,max)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
 if(index===0){if(r.fingerprint!==null||r.records!==null)throw Error('recovery_bundle_cycle_invalid_report');}
 else if(!sha(r.fingerprint)||!count(r.records,0,6000))throw Error('recovery_bundle_cycle_invalid_report');
 if(index<2){if(r.assets!==null)throw Error('recovery_bundle_cycle_invalid_report');}
 else if(!count(r.assets,0,Math.min(1200,r.records)))throw Error('recovery_bundle_cycle_invalid_report');
 if(index<3){if(r.bundleDigest!==null||r.bytes!==null)throw Error('recovery_bundle_cycle_invalid_report');}
 else if(!sha(r.bundleDigest)||!count(r.bytes,1,180*1024*1024))throw Error('recovery_bundle_cycle_invalid_report');
 return r;
}
function write(directory,r){validate(r,r.institutionId,r.sourceProject);const name=`bundle-cycle-${r.runId}.json`,raw=Buffer.from(JSON.stringify(r,null,2));IO.write(directory,name,raw);if(!IO.read(directory,name,16384).equals(raw))throw Error('recovery_bundle_cycle_report_failed');return {...r,reportFile:name};}
module.exports={validate,write};
