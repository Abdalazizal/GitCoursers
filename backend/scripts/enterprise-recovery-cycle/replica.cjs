'use strict';
const IO=require('../institution-media-backup/io.cjs'),E=require('../policy-history-recovery/crypto.cjs'),M=require('../policy-history-recovery/manifest.cjs'),{createHash}=require('node:crypto');
const sha=b=>createHash('sha256').update(b).digest('hex');
function inspect(directory,name,o){const bytes=IO.read(IO.root(directory),name,E.MAX_FILE),m=E.open(new TextDecoder('utf-8',{fatal:true}).decode(bytes),o.password,o.inst,o.types),v=M.validate(m,o.inst,o.types);if(v.sourceProject!==o.source)throw Error('recovery_enterprise_policy_scope');return {bytes,digest:sha(bytes),fingerprint:v.fingerprint,records:v.records};}
function replicate(primary,replica,name,o){const a=inspect(primary,name,o);IO.write(IO.root(replica),name,a.bytes);const b=inspect(replica,name,o);if(a.digest!==b.digest||a.fingerprint!==b.fingerprint||a.records!==b.records)throw Error('recovery_enterprise_replica_mismatch');return {digest:a.digest,fingerprint:a.fingerprint,records:a.records,bytes:a.bytes.length};}
module.exports={inspect,replicate};
