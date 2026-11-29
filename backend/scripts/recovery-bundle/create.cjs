'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),F=require('./files.cjs'),P=require('./plan.cjs'),V=require('./verify.cjs');
function create(o,approval){const p=P.prepare(o);if(approval!==p.approval)throw Error('recovery_bundle_stale_approval');
 // Exclusive directory creation. Partial directories are never accepted or overwritten.
 let dir;try{dir=IO.newDir(p.destination);}catch(e){if(e.code!=='EEXIST')throw e;const old=V.verify({...o,directory:p.destination});if(old.bundleDigest!==p.summary.bundleDigest)throw Error('recovery_bundle_destination_conflict');return {...old,status:'existing_verified'};}
 const media=IO.newDir(path.join(dir,'media'));F.copy(p.academic,dir,p.receipt.academic);
 for(const e of p.receipt.media)F.copy(path.join(p.media,e.name),media,e);
 IO.write(dir,'receipt.json',Buffer.from(JSON.stringify(p.receipt,null,2)));
 const verified=V.verify({...o,directory:dir});if(verified.bundleDigest!==p.summary.bundleDigest)throw Error('recovery_bundle_copy_failed');
 return {...verified,status:'created_verified'};
}
module.exports={create};
