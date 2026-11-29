'use strict';
const path=require('node:path'),P=require('./plan.cjs'),V=require('./verify.cjs'),IO=require('../workspace-archive-io.cjs');
// No source removal, no overwrite, and no hidden cleanup on interruption.
// The same approved plan can resume after a partially completed copy.
function copy(options,approval){if(typeof approval!=='string'||!/^[a-f0-9]{64}$/.test(approval))throw Error('recovery_replica_invalid_approval');const p=P.prepare(options);if(p.approval!==approval)throw Error('recovery_replica_stale_approval');const entries=[];
 for(const entry of p.manifest.entries){const src=path.join(p.manifest.from,entry.name),dst=path.join(p.manifest.to,entry.name);const check=V.verified(src,entry.name,options);if(check.entry.sha256!==entry.sha256)throw Error('recovery_replica_stale_source');let state=P.targetState(dst,entry,options);if(state==='missing'){try{IO.writeNew(dst,check.raw);state='created';}catch(e){if(e.code!=='EEXIST')throw e;state=P.targetState(dst,entry,options);}}if(P.targetState(dst,entry,options)!=='identical')throw Error('recovery_replica_verify_failed');entries.push({...entry,state});}
 return {scope:'academic_archive_replica_verified',institutionId:p.manifest.institutionId,sourceProject:p.manifest.sourceProject,approval,entries,created:entries.filter(e=>e.state==='created').length,identical:entries.filter(e=>e.state==='identical').length,deleted:0};}
module.exports={copy};
