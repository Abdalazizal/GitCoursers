'use strict';
// A single unattended run for an OS scheduler. The input is a previously
// exported workspace JSON, not a direct Firebase or device database snapshot.
const fs=require('node:fs'),path=require('node:path'),{createHash}=require('node:crypto');
const C=require('./workspace-archive-contract.cjs'),E=require('./workspace-archive-crypto.cjs'),F=require('./workspace-archive-io.cjs');
function run({scope,source,destination,password,clock=()=>new Date()}){
 const uid=C.account(scope==='--guest'?null:scope),data=F.read(source,C.MAX_PLAIN);C.parse(data);
 if(!fs.statSync(destination).isDirectory())throw Error('invalid_destination');
 const day=clock().toISOString().slice(0,10),hash=createHash('sha256').update(data).digest('hex');
 // Scope is hidden from filenames; same contents for different users cannot collide.
 const identity=createHash('sha256').update(JSON.stringify([uid,hash])).digest('hex');
 const target=path.join(destination,`shca-${day}-${identity}.shcaenc`);
 if(fs.existsSync(target)){
  if(E.decrypt(F.read(target,C.MAX_FILE),password,uid)!==data)throw Error('existing_archive_mismatch');
  return {status:'existing_verified',file:path.basename(target)};
 }
 const encrypted=E.encrypt(data,password,uid);
 if(E.decrypt(encrypted,password,uid)!==data)throw Error('verification_failed');
 F.writeNew(target,encrypted);
 if(E.decrypt(F.read(target,C.MAX_FILE),password,uid)!==data)throw Error('readback_failed');
 return {status:'created_verified',file:path.basename(target)};
}
if(require.main===module){try{const [scope,source,destination,...extra]=process.argv.slice(2);if(!scope||!source||!destination||extra.length)throw Error('usage: workspace-archive-schedule.cjs <UID or --guest> <export.json> <existing destination directory>');console.log(JSON.stringify(run({scope,source,destination,password:process.env.SHCA_ARCHIVE_PASSWORD})));}catch(e){console.error('Scheduled archive failed:',e.code??'invalid input, password or storage');process.exitCode=1;}}
module.exports={run};
