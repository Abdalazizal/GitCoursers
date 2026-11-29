'use strict';
const C=require('./workspace-archive-contract.cjs'),E=require('./workspace-archive-crypto.cjs'),P=require('./workspace-archive-plan.cjs'),F=require('./workspace-archive-io.cjs');
function run(args,env=process.env){const [action,scope,...paths]=args;const uid=C.account(scope==='--guest'?null:scope);const pass=env.SHCA_ARCHIVE_PASSWORD;const get=p=>F.read(p,C.MAX_PLAIN),open=p=>E.decrypt(F.read(p,C.MAX_FILE),pass,uid);
 switch(action){
  case 'encrypt':{if(paths.length!==2)break;const raw=get(paths[0]);const encrypted=E.encrypt(raw,pass,uid);if(E.decrypt(encrypted,pass,uid)!==raw)throw Error('verification_failed');F.writeNew(paths[1],encrypted);return {status:'encrypted_and_verified'};}
  case 'verify':{if(paths.length!==1)break;const data=C.parse(open(paths[0]));return {status:'verified',sections:Object.entries(data.collections).map(([key,rows])=>({key,count:rows.length}))};}
  case 'preview':{if(paths.length!==2)break;return P.preview(get(paths[0]),open(paths[1]));}
  case 'merge':{if(paths.length!==3)break;const raw=P.merge(get(paths[0]),open(paths[1]));const encrypted=E.encrypt(raw,pass,uid);if(E.decrypt(encrypted,pass,uid)!==raw)throw Error('verification_failed');F.writeNew(paths[2],encrypted);return {status:'merged_new_encrypted_file'};}
 }
 throw Error('usage: encrypt|verify|preview|merge <account UID or --guest> <input> [input/output] [output]');
}
if(require.main===module){try{console.log(JSON.stringify(run(process.argv.slice(2)),null,2));}catch(e){console.error('Workspace archive operation failed:',e.code??(e.message.startsWith('usage:')?e.message:'invalid input, password, scope, conflict or I/O'));process.exitCode=1;}}
module.exports={run};
