'use strict';
const C=require('./config.cjs'),R=require('./run.cjs'),S=require('../institution-media/storage.cjs'),A=require('../institution-recovery/read.cjs');
async function dispatch(cmd,file,args,env){
 if(cmd==='bundle-cycle-preview'&&args.length===0)return C.preview(C.load(file));
 if(cmd!=='bundle-cycle-run'||args.length!==2||args[1]!=='--include-sensitive-academic-content')throw Error('recovery_invalid_command');
 const config=C.load(file);C.approved(config,args[0]);
 if(env.GOOGLE_CLOUD_PROJECT!==config.sourceProject)throw Error('recovery_project_env_mismatch');
 if([env.SHCA_RECOVERY_PASSWORD,env.SHCA_MEDIA_BACKUP_PASSWORD].some(v=>typeof v!=='string'||v.length<12||v.length>128))throw Error('recovery_invalid_password');
 const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app'),{Timestamp,GeoPoint,getFirestore}=require('firebase-admin/firestore'),{getStorage}=require('firebase-admin/storage');
 const types={Timestamp,GeoPoint},app=initializeApp({projectId:config.sourceProject,storageBucket:config.bucket,credential:applicationDefault()},'institution-bundle-cycle');
 try{const db=getFirestore(app),bucket=getStorage(app).bucket(config.bucket);return await R.run({config,approval:args[0],password:env.SHCA_RECOVERY_PASSWORD,mediaPassword:env.SHCA_MEDIA_BACKUP_PASSWORD,types,env,snapshot:()=>A.snapshot({db,sourceProject:config.sourceProject,institutionId:config.institutionId,types}),inventory:()=>S.inventory(bucket,config.institutionId),open:(n,g)=>S.open(bucket,n,g)});}finally{await deleteApp(app);}
}
module.exports={dispatch};
