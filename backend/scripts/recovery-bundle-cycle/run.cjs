'use strict';
const path=require('node:path'),{randomUUID}=require('node:crypto'),C=require('./config.cjs'),T=require('./receipt.cjs'),L=require('../recovery-cycle/lock.cjs'),M=require('../institution-recovery/manifest.cjs'),E=require('../institution-recovery/crypto.cjs'),IO=require('../institution-media-backup/io.cjs'),X=require('../recovery-bundle/export-media.cjs'),P=require('../recovery-bundle/plan.cjs'),B=require('../recovery-bundle/create.cjs'),R=require('../recovery-bundle/replicate.cjs');
async function run({config,approval,password,mediaPassword,types,snapshot,inventory,open,clock=()=>new Date(),env=process.env}){
 const p=C.approved(config,approval),c=p.config,inst=c.institutionId,source=c.sourceProject;
 if(env.GOOGLE_CLOUD_PROJECT!==source)throw Error('recovery_project_env_mismatch');
 if([password,mediaPassword].some(v=>typeof v!=='string'||v.length<12||v.length>128))throw Error('recovery_invalid_password');
 const start=clock();if(!(start instanceof Date)||!Number.isFinite(start.getTime()))throw Error('recovery_cycle_invalid_clock');
 const runId=randomUUID(),name=`bundle-${runId}`,unlock=L.acquire(c,runId);
 const report={scope:'academic_media_bundle_cycle_v1',institutionId:inst,sourceProject:source,runId,approval,startedAt:start.toISOString(),finishedAt:null,stage:'snapshot',status:'failed',fingerprint:null,bundleDigest:null,records:null,assets:null,bytes:null,remoteWrites:0,deleted:0};
 const common={inst,source,types,password,mediaPassword};
 try{
  try{
   const manifest=await snapshot(),checked=M.validate(manifest,inst,types);if(checked.sourceProject!==source)throw Error('recovery_bundle_scope_mismatch');
   const work=IO.newDir(path.join(c.workDirectory,name)),academic=path.join(work,'academic.shcaenc'),media=path.join(work,'media');
   IO.write(work,'academic.shcaenc',Buffer.from(E.seal(manifest,password,inst,types)));
   report.fingerprint=checked.fingerprint;report.records=checked.records;report.stage='media';
   const exported=await X.exportMedia({...common,academic,dir:media,inventory,open});if(exported.fingerprint!==checked.fingerprint)throw Error('recovery_bundle_source_changed');
   report.assets=exported.matched;report.stage='primary';
   const destination=path.join(c.primaryDirectory,name),options={...common,academic,media,destination},plan=P.preview(options);
   const primary=B.create(options,plan.approval);if(primary.fingerprint!==checked.fingerprint||primary.assets!==report.assets)throw Error('recovery_bundle_source_changed');
   report.bundleDigest=primary.bundleDigest;report.bytes=primary.bytes;report.stage='replica';
   const replicaOptions={...common,directory:destination,destination:path.join(c.replicaDirectory,name)},replicaPlan=R.preview(replicaOptions),replica=R.replicate(replicaOptions,replicaPlan.approval);
   if(replica.bundleDigest!==primary.bundleDigest)throw Error('recovery_bundle_copy_failed');
   report.stage='complete';report.status='verified';
  }catch(_){/* retain all artifacts; no content or paths in report */}
  const end=clock();report.finishedAt=new Date(Math.max(start.getTime(),end.getTime())).toISOString();return T.write(c.reportDirectory,report);
 }finally{unlock();}
}
module.exports={run};
