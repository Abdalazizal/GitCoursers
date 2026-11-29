'use strict';
const fs=require('node:fs'),E=require('../institution-recovery/crypto.cjs');
const MAX_ATTEMPTS=128,MAX_BYTES=1024*1024*1024;
// Charge bytes before decryption (including failures), deterministic newest first.
// No skipping an older large file to classify it as safe. Every unexamined file
// is explicitly held by the retention policy.
function verifyAll(items,options,verify,{maxAttempts=MAX_ATTEMPTS,maxBytes=MAX_BYTES}={}){
 if(!Number.isSafeInteger(maxAttempts)||maxAttempts<1||maxAttempts>MAX_ATTEMPTS||!Number.isSafeInteger(maxBytes)||maxBytes<1||maxBytes>MAX_BYTES)throw Error('recovery_inventory_budget_invalid');
 let attempted=0,chargedBytes=0,skipped=0;const entries=[];
 const sorted=[...items].sort((a,b)=>(b.parsed?.time??-1)-(a.parsed?.time??-1)||a.name.localeCompare(b.name));
 for(const item of sorted){
  if(!item.parsed||!item.regular){entries.push({name:item.name,status:'invalid_name_or_type'});continue;}
  let stat;try{stat=fs.lstatSync(item.path);}catch{entries.push({name:item.name,status:'unverified'});continue;}
  if(!stat.isFile()||stat.isSymbolicLink()||stat.size<1||stat.size>E.MAX_FILE){entries.push({name:item.name,status:'unverified'});continue;}
  if(attempted>=maxAttempts||chargedBytes+stat.size>maxBytes){skipped++;entries.push({name:item.name,status:'budget_exceeded'});continue;}
  attempted++;chargedBytes+=stat.size;entries.push(verify(item,{...options,maxRead:stat.size}));
 }
 return {entries,budget:{attempted,chargedBytes,skipped,maxAttempts,maxBytes}};
}
module.exports={verifyAll,MAX_ATTEMPTS,MAX_BYTES};
