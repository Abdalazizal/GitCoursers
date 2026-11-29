'use strict';
const path=require('node:path'),F=require('./files.cjs'),C=require('./contract.cjs'),M=require('../institution-recovery/manifest.cjs'),E=require('../institution-recovery/crypto.cjs'),A=require('../institution-media-backup/archive.cjs'),B=require('../institution-recovery/media-match.cjs');
function inspectContent({academic,media,inst,source,types,password,mediaPassword}){
 const raw=F.read(academic,E.MAX_FILE),m=E.open(new TextDecoder('utf-8',{fatal:true}).decode(raw),password,inst,types),s=M.validate(m,inst,types);
 if(s.sourceProject!==source)throw Error('recovery_bundle_scope_mismatch');
 const before=F.media(media),entries=A.inspectVerified(media,inst,mediaPassword),match=B.match({manifest:m,inst,types,entries});
 if(!match.consistent)throw Error('recovery_bundle_media_mismatch');
 const after=F.media(media);if(JSON.stringify(before)!==JSON.stringify(after))throw Error('recovery_bundle_source_changed');
 const receipt={format:C.FORMAT,institutionId:inst,sourceProject:source,fingerprint:s.fingerprint,records:s.records,assets:entries.length,academic:{name:'academic.shcaenc',bytes:raw.length,sha256:F.hash(raw)},media:after};
 return {receipt,summary:C.validate(receipt,inst,source),manifest:m,entries};
}
function inspect(o){const {receipt,summary}=inspectContent(o);return {receipt,summary};}
module.exports={inspect,inspectContent};
