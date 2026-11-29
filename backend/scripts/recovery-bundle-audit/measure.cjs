'use strict';
const fs=require('node:fs'),path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),F=require('../recovery-bundle/files.cjs');
const MAX_SIDE=181*1024*1024,MAX_BATCH=1024*1024*1024;
function size(file,max){const s=fs.lstatSync(file);if(!s.isFile()||s.isSymbolicLink()||s.size<1||s.size>max)throw Error('recovery_bundle_audit_invalid_file');return s.size;}
// Metadata preflight before expensive decryption. The verifier independently
// rechecks its own file/content limits. An operator must prevent concurrent edits.
function measure(directory){const dir=IO.root(directory);IO.exactFiles(dir,['academic.shcaenc','media','receipt.json']);let bytes=size(path.join(dir,'academic.shcaenc'),F.limit('academic.shcaenc'))+size(path.join(dir,'receipt.json'),512*1024);const media=IO.root(path.join(dir,'media'));const names=fs.readdirSync(media);if(names.length<2||names.length>1202||names.some(n=>!F.name(n)))throw Error('recovery_bundle_audit_invalid_files');for(const n of names){bytes+=size(path.join(media,n),F.limit(n));if(bytes>MAX_SIDE)throw Error('recovery_bundle_audit_size');}return bytes;}
module.exports={measure,MAX_SIDE,MAX_BATCH};
