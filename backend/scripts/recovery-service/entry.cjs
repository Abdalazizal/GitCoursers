'use strict';
const C=require('./config.cjs'),S=require('./credentials.cjs');
function environment(env,project){if(env.GOOGLE_CLOUD_PROJECT!==project||env.FIRESTORE_EMULATOR_HOST||env.FIREBASE_STORAGE_EMULATOR_HOST||env.STORAGE_EMULATOR_HOST||env.FIREBASE_AUTH_EMULATOR_HOST||env.GCLOUD_PROJECT&&env.GCLOUD_PROJECT!==project)throw Error('recovery_service_project_or_emulator_mismatch');}
async function main(args,env=process.env,dispatch=require('../recovery-bundle-cycle/cli.cjs').dispatch){
 const [cmd,configFile,approvalFile,root]=args;
 if(cmd==='preview'&&args.length===3)return C.prepare(configFile,null,approvalFile);
 if(cmd!=='run'||args.length!==4)throw Error('recovery_invalid_command');
 const p=C.prepare(configFile,approvalFile,root);environment(env,p.config.sourceProject);const {password,mediaPassword}=S.read(env);
 // Do not put credentials into process.env or command-line arguments. The
 // existing cycle reads only the private env-shaped object; ADC uses the
 // actual service identity / GOOGLE_APPLICATION_CREDENTIALS.
 return dispatch('bundle-cycle-run',configFile,[p.approval,'--include-sensitive-academic-content'],{...env,SHCA_RECOVERY_PASSWORD:password,SHCA_MEDIA_BACKUP_PASSWORD:mediaPassword});
}
if(require.main===module)main(process.argv.slice(2)).then(r=>{console.log(JSON.stringify(r,null,2));if(r.status&&r.status!=='verified')process.exitCode=1;}).catch(e=>{console.error('Recovery service failed:',/^recovery_[a-z_]+$/.test(e.message)?e.message:'operation_failed');process.exitCode=1;});
module.exports={main,environment};
