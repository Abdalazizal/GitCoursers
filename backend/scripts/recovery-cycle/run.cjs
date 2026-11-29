'use strict';
const {randomUUID}=require('node:crypto'),C=require('./config.cjs'),L=require('./lock.cjs'),T=require('./report.cjs'),M=require('../institution-recovery/manifest.cjs'),S=require('../institution-recovery/schedule.cjs'),P=require('../recovery-replica/plan.cjs'),R=require('../recovery-replica/copy.cjs'),I=require('../recovery-inventory/index.cjs'),V=require('./coverage.cjs');
// A cycle is intentionally not atomic across drives. A verified primary may
// survive a replica failure; the report identifies the last completed stage.
async function run({config,approval,password,types,snapshot,clock=()=>new Date(),env=process.env}){
 const p=C.approved(config,approval),c=p.config,inst=c.institutionId,source=c.sourceProject;
 if(env.GOOGLE_CLOUD_PROJECT!==source)throw Error('recovery_project_env_mismatch');
 if(typeof password!=='string'||password.length<12||password.length>128)throw Error('recovery_invalid_password');
 const start=clock();if(!(start instanceof Date)||!Number.isFinite(start.getTime()))throw Error('recovery_cycle_invalid_clock');
 const runId=randomUUID(),release=L.acquire(c,runId);
 const report={scope:'academic_recovery_cycle_v1',institutionId:inst,sourceProject:source,runId,approval:p.approval,startedAt:start.toISOString(),finishedAt:null,status:'failed',stage:'snapshot',archive:null,replica:null,primaryInventory:null,replicaInventory:null,coverage:null,deleted:0};
 try{
  try{
   const manifest=await snapshot();const checked=M.validate(manifest,inst,types);if(checked.sourceProject!==source)throw Error('recovery_scope_mismatch');
   report.stage='primary';const a=S.save({manifest,inst,types,password,directory:c.primaryDirectory,clock:()=>start});
   report.archive={file:a.file,fingerprint:a.fingerprint,records:a.records,status:a.status};
   report.stage='replica';const opts={inst,source,types,password,directory:c.primaryDirectory,destination:c.replicaDirectory,selection:[a.file]};
   const plan=P.preview(opts),copy=R.copy(opts,plan.approval);report.replica={sha256:copy.entries[0].sha256,bytes:copy.entries[0].bytes,status:copy.entries[0].state};
   report.stage='inventory';const options={inst,source,types,password,keep:c.keep,days:c.days,clock:()=>start.getTime()};
   const primary=I.inventory({...options,directory:c.primaryDirectory});report.primaryInventory=T.metrics(primary);
   const replica=I.inventory({...options,directory:c.replicaDirectory});report.replicaInventory=T.metrics(replica);
   report.coverage=V.compare(primary,replica);
   report.stage='complete';report.status=report.primaryInventory.hold||report.replicaInventory.hold||V.requiresReview(report.coverage)?'review_required':'verified';
  }catch(_){report.status='failed';}
  const end=clock();report.finishedAt=new Date(Math.max(start.getTime(),end.getTime())).toISOString();const receipt=T.save(c.reportDirectory,report);return {...report,...receipt};
 }finally{release();}
}
module.exports={run};
