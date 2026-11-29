'use strict';
const fs=require('node:fs'),path=require('node:path');
const {digest}=require('../../functions/institution_readiness/digest.cjs');
// Never automatically break a lock left by a terminated process. A trusted
// operator must confirm there is no active process before removing it.
function acquire(c,runId){const file=path.join(c.reportDirectory,`cycle-${digest([c.sourceProject,c.institutionId])}.lock`);let fd;
 try{fd=fs.openSync(file,'wx',0o600);}catch(e){if(e.code==='EEXIST')throw Error('recovery_cycle_locked');throw e;}
 try{fs.writeFileSync(fd,JSON.stringify({runId,pid:process.pid}));fs.fsyncSync(fd);}catch(e){fs.closeSync(fd);throw e;}
 const stat=fs.fstatSync(fd);fs.closeSync(fd);
 return ()=>{const current=fs.lstatSync(file);if(current.isSymbolicLink()||current.ino!==stat.ino||current.dev!==stat.dev)throw Error('recovery_cycle_lock_changed');fs.unlinkSync(file);};
}
module.exports={acquire};
