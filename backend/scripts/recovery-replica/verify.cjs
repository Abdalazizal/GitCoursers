'use strict';
const {createHash}=require('node:crypto'),M=require('../institution-recovery/manifest.cjs'),E=require('../institution-recovery/crypto.cjs'),IO=require('../workspace-archive-io.cjs'),{parse}=require('../recovery-inventory/contract.cjs');
function verified(file,name,{inst,source,types,password}){const raw=IO.read(file,E.MAX_FILE),m=M.validate(E.open(raw,password,inst,types),inst,types),parsed=parse(name);if(!parsed||m.sourceProject!==source||m.fingerprint!==parsed.fingerprint)throw Error('recovery_replica_scope_mismatch');return {raw,entry:{name,fingerprint:m.fingerprint,sha256:createHash('sha256').update(raw).digest('hex'),bytes:Buffer.byteLength(raw)}};}
module.exports={verified};
