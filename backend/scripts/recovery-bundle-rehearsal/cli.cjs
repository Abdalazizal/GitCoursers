'use strict';
const P=require('./plan.cjs'),R=require('./run.cjs'),{guard}=require('../institution-rehearsal/guard.cjs');
async function dispatch(cmd,o,args,env){const [directory,target,mediaDestination,confirmation,approval,consent]=args,options={...o,directory,target,mediaDestination,confirmation,env};
 if(cmd==='bundle-rehearsal-preview'&&args.length===3)return P.preview(options);
 if(!((cmd==='bundle-rehearsal-run'&&args.length===6&&consent==='--allow-local-plaintext-media')||(cmd==='bundle-rehearsal-check'&&args.length===5)))throw Error('recovery_invalid_command');
 guard(options);if(env!==process.env)throw Error('recovery_rehearsal_process_environment_required');
 const {initializeApp,deleteApp}=require('firebase-admin/app'),{getFirestore}=require('firebase-admin/firestore'),app=initializeApp({projectId:target},'bundle-rehearsal');try{return await R[cmd==='bundle-rehearsal-run'?'run':'check']({...options,db:getFirestore(app),allowPlaintext:consent==='--allow-local-plaintext-media'},approval);}finally{await deleteApp(app);}}
module.exports={dispatch};
