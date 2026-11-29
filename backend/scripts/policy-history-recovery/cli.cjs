'use strict';
const {project}=require('../institution-recovery/manifest.cjs'),C=require('../../functions/institution_readiness/contract.cjs'),Read=require('./read.cjs'),Report=require('./report.cjs'),Rehearsal=require('./rehearsal.cjs'),{guard}=require('../institution-rehearsal/guard.cjs');
async function dispatch(cmd,inst,args,env,types){const [source,file,...rest]=args;project(source);C.institution(inst);if(typeof file!=='string'||[env.SHCA_POLICY_ARCHIVE_PASSWORD].some(p=>typeof p!=='string'||p.length<12||p.length>128))throw Error('policy_archive_invalid_command');const opts={source,inst,file,types,password:env.SHCA_POLICY_ARCHIVE_PASSWORD};
 if(cmd==='policy-history-export'&&rest.length===1&&rest[0]==='--include-policy-history'){if(env.GOOGLE_CLOUD_PROJECT!==source||env.FIRESTORE_EMULATOR_HOST)throw Error('policy_archive_project_scope');return withDb(source,async db=>Report.save(opts,await Read.snapshot({...opts,db})),false);}
 if(cmd==='policy-history-report'&&rest.length===1)return Report.write(opts,rest[0]);
 if(cmd==='policy-history-verify'&&!rest.length)return Report.report(Report.load(opts),inst,types);
 if(cmd==='policy-history-batch-preview'&&rest.length===1)return require('../policy-history-batch/plan.cjs').build({...opts,m:Report.load(opts),target:rest[0]}).report;
 if(['policy-history-batch-rehearse','policy-history-batch-check'].includes(cmd)&&rest.length===3){const [target,confirmation,approval]=rest,m=Report.load(opts);guard({target,inst,source,env,confirmation});if(env!==process.env)throw Error('policy_archive_process_env');return withDb(target,db=>require('../policy-history-batch/run.cjs')[cmd.endsWith('-check')?'check':'run']({...opts,db,m,target,confirmation,approval,env}),true);}
 if(cmd==='policy-history-preview'&&rest.length===1)return Rehearsal.preview({...opts,m:Report.load(opts),target:rest[0]});
 if(['policy-history-rehearse','policy-history-check'].includes(cmd)&&rest.length===3){const [target,confirmation,approval]=rest,m=Report.load(opts);guard({target,inst,source,env,confirmation});if(env!==process.env)throw Error('policy_archive_process_env');return withDb(target,db=>Rehearsal[cmd==='policy-history-check'?'check':'run']({...opts,db,m,target,confirmation,approval,env}),true);}
 throw Error('policy_archive_invalid_command');
}
async function withDb(id,fn,emulator){const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app'),{getFirestore}=require('firebase-admin/firestore');const app=initializeApp({projectId:id,...(emulator?{}:{credential:applicationDefault()})},'policy-history-recovery');try{return await fn(getFirestore(app));}finally{await deleteApp(app);}}
module.exports={dispatch};
