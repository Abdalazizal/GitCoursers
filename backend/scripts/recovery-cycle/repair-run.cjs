'use strict';
const {randomUUID}=require('node:crypto'),path=require('node:path'),C=require('./config.cjs'),P=require('./repair-plan.cjs'),L=require('./lock.cjs'),R=require('../recovery-replica/copy.cjs'),IO=require('../workspace-archive-io.cjs');
function run(opts,approval){if(typeof approval!=='string'||!/^[a-f0-9]{64}$/.test(approval))throw Error('recovery_cycle_stale_approval');const c=C.config(opts.config),runId=randomUUID(),release=L.acquire(c,runId);
 try{const p=P.prepare({...opts,config:c});if(p.report.approval!==approval||!p.options)throw Error('recovery_cycle_stale_approval');const copy=R.copy(p.options,p.copyApproval);const report={scope:'academic_recovery_history_repair_verified',institutionId:c.institutionId,sourceProject:c.sourceProject,runId,approval,entries:copy.entries,created:copy.created,identical:copy.identical,remainingAfterSelection:p.report.remainingAfterSelection,deleted:0};const file=path.join(c.reportDirectory,`repair-${runId}.json`),raw=JSON.stringify(report,null,2);IO.writeNew(file,raw);if(IO.read(file,65536)!==raw)throw Error('recovery_cycle_report_verify');return {...report,file:path.basename(file)};
 }finally{release();}}
module.exports={run};
