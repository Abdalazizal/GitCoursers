'use strict';
const P=require('./plan.cjs'),V=require('./verify.cjs'),C=require('./create.cjs'),X=require('./export-media.cjs'),S=require('../institution-media/storage.cjs'),M=require('../institution-recovery/manifest.cjs');
async function dispatch(cmd,inst,rest,env,types){
 const [source,...args]=rest;M.project(source);const o={inst,source,types,password:env.SHCA_RECOVERY_PASSWORD,mediaPassword:env.SHCA_MEDIA_BACKUP_PASSWORD};
 if(['bundle-rehearsal-preview','bundle-rehearsal-run','bundle-rehearsal-check'].includes(cmd))return require('../recovery-bundle-rehearsal/cli.cjs').dispatch(cmd,o,args,env);
 if(['bundle-audit','bundle-audit-report','bundle-repair-preview','bundle-repair-copy'].includes(cmd))return require('../recovery-bundle-audit/cli.cjs').dispatch(cmd,o,args);
 if(['bundle-stage-preview','bundle-stage-create','bundle-stage-verify'].includes(cmd)){
  const output={outputPassword:env.SHCA_STAGE_RECOVERY_PASSWORD,outputMediaPassword:env.SHCA_STAGE_MEDIA_PASSWORD};
  if(cmd==='bundle-stage-verify'&&args.length===2)return require('../recovery-bundle-stage/run.cjs').verify({...o,...output,targetProject:args[0],destination:args[1]});
  if((cmd==='bundle-stage-preview'&&args.length===4)||(cmd==='bundle-stage-create'&&args.length===5)){
   const [directory,targetProject,targetDirectory,destination,approval]=args;M.project(targetProject);
   const opts={...o,...output,directory,targetProject,targetDirectory,destination,targetPassword:env.SHCA_TARGET_RECOVERY_PASSWORD,targetMediaPassword:env.SHCA_TARGET_MEDIA_PASSWORD};
   return cmd==='bundle-stage-preview'?require('../recovery-bundle-stage/prepare.cjs').preview(opts):require('../recovery-bundle-stage/run.cjs').run(opts,approval);
  }throw Error('recovery_invalid_command');
 }
 if(cmd==='bundle-migration-report'&&args.length===4){const [directory,targetProject,targetDirectory,file]=args;M.project(targetProject);return require('../recovery-bundle-migration/report.cjs').write({...o,directory,targetProject,targetDirectory,targetPassword:env.SHCA_TARGET_RECOVERY_PASSWORD,targetMediaPassword:env.SHCA_TARGET_MEDIA_PASSWORD},file);}
 if(cmd==='bundle-retention-report'&&args.length===7){const [primary,replica,reportDirectory,minDistinct,minRuns,minDays,file]=args;if(![minDistinct,minRuns,minDays].every(v=>/^\d+$/.test(v)))throw Error('recovery_bundle_retention_invalid_policy');return require('../recovery-bundle-retention/report.cjs').write({...o,primary,replica,reportDirectory,policy:{minDistinct:Number(minDistinct),minRuns:Number(minRuns),minDays:Number(minDays)}},file);}
 if(cmd==='bundle-preview'&&args.length===3)return P.preview({...o,academic:args[0],media:args[1],destination:args[2]});
 if(cmd==='bundle-create'&&args.length===4)return C.create({...o,academic:args[0],media:args[1],destination:args[2]},args[3]);
 if(cmd==='bundle-replica-preview'&&args.length===2)return require('./replicate.cjs').preview({...o,directory:args[0],destination:args[1]});
 if(cmd==='bundle-replica-copy'&&args.length===3)return require('./replicate.cjs').replicate({...o,directory:args[0],destination:args[1]},args[2]);
 if(cmd==='bundle-report'&&args.length===2)return require('./report.cjs').writeReport({...o,directory:args[0]},args[1]);
 if(cmd==='bundle-verify'&&args.length===1)return V.verify({...o,directory:args[0]});
 if(cmd==='bundle-export-media'&&args.length===3){const [academic,bucket,dir]=args;
  if(env.GOOGLE_CLOUD_PROJECT!==source||![`${source}.appspot.com`,`${source}.firebasestorage.app`].includes(bucket))throw Error('recovery_bundle_scope_mismatch');
  const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app'),{getStorage}=require('firebase-admin/storage');const app=initializeApp({projectId:source,storageBucket:bucket,credential:applicationDefault()},'institution-frozen-media');
  try{const b=getStorage(app).bucket(bucket);return await X.exportMedia({...o,academic,dir,inventory:()=>S.inventory(b,inst),open:(n,g)=>S.open(b,n,g)});}finally{await deleteApp(app);}
 }
 throw Error('recovery_invalid_command');
}
module.exports={dispatch};
