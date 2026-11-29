'use strict';
const M=require('../institution-recovery/manifest.cjs'),E=require('../institution-recovery/crypto.cjs'),IO=require('../workspace-archive-io.cjs');
function verify(item,{inst,types,password,source,maxRead=E.MAX_FILE}){if(!item.parsed||!item.regular)return {name:item.name,status:'invalid_name_or_type'};try{const s=M.validate(E.open(IO.read(item.path,Math.min(maxRead,E.MAX_FILE)),password,inst,types),inst,types);if(s.sourceProject!==source||s.fingerprint!==item.parsed.fingerprint)return {name:item.name,status:'scope_or_fingerprint_mismatch'};return {name:item.name,status:'verified',day:item.parsed.day,time:item.parsed.time,fingerprint:s.fingerprint,records:s.records,encodedBytes:s.encodedBytes};}catch{return {name:item.name,status:'unverified'};}}
module.exports={verify};
