'use strict';
const F=require('./files.cjs'),M=require('../institution-recovery/manifest.cjs'),E=require('../institution-recovery/crypto.cjs'),P=require('../institution-recovery/metadata.cjs'),A=require('../institution-media-backup/archive.cjs'),B=require('../institution-recovery/media-match.cjs');
async function exportMedia({academic,dir,inst,source,types,password,mediaPassword,inventory,open}){
 const m=E.open(new TextDecoder('utf-8',{fatal:true}).decode(F.read(academic,E.MAX_FILE)),password,inst,types);
 if(M.validate(m,inst,types).sourceProject!==source)throw Error('recovery_bundle_scope_mismatch');
 const meta=P.project(m,inst,types);if(meta.invalid.some(x=>x.section==='assets'))throw Error('recovery_invalid_asset_metadata');
 await A.create({dir,inst,rows:meta.data.assets,objects:await inventory(),open,password:mediaPassword});
 const checked=B.verify({manifest:m,inst,types,directory:dir,password:mediaPassword});
 if(!checked.consistent)throw Error('recovery_bundle_media_mismatch');return {...checked,fingerprint:M.validate(m,inst,types).fingerprint};
}
module.exports={exportMedia};
