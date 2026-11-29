'use strict';
const C=require('./config.cjs'),I=require('../recovery-inventory/index.cjs'),P=require('../recovery-replica/plan.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
// The archive date is an operational filename hint, not a trusted timestamp.
// Prioritize newest named files; do not automatically delete or overwrite.
function prepare({config,password,types,clock=()=>Date.now()}){
 const p=C.preview(config),c=p.config,inst=c.institutionId,source=c.sourceProject,opts={inst,source,types,password,keep:c.keep,days:c.days,clock};
 const a=I.inventory({...opts,directory:c.primaryDirectory}),b=I.inventory({...opts,directory:c.replicaDirectory});
 if(a.unverified||b.unverified||a.future||b.future)throw Error('recovery_cycle_repair_hold');
 const names=new Set(b.entries.filter(r=>r.status==='verified').map(r=>r.name));
 const missing=a.entries.filter(r=>r.status==='verified'&&!names.has(r.name)).sort((x,y)=>y.time-x.time||x.name.localeCompare(y.name));
 const selection=missing.slice(0,20).map(r=>r.name),base={scope:'academic_recovery_history_repair_preview',institutionId:inst,sourceProject:source,missingCount:missing.length,remainingAfterSelection:missing.length-selection.length,entries:[],approval:null,deleted:0};
 if(!selection.length)return {report:base,config:c,options:null,copyApproval:null};
 const options={inst,source,types,password,directory:c.primaryDirectory,destination:c.replicaDirectory,selection},plan=P.preview(options);
 const approval=digest({config:p.approval,copy:plan.approval,missing:missing.map(x=>x.name)});
 return {report:{...base,entries:plan.entries,approval},config:c,options,copyApproval:plan.approval};
}
function preview(opts){return prepare(opts).report;}
module.exports={prepare,preview};
