'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const IO=require('../institution-media-backup/io.cjs'),E=require('../institution-recovery/crypto.cjs');
const hash=b=>crypto.createHash('sha256').update(b).digest('hex');
const name=n=>typeof n==='string'&&/^(salt\.bin|manifest\.enc|asset_[0-9]{4}\.enc)$/.test(n);
const limit=n=>n==='academic.shcaenc'?E.MAX_FILE:n==='manifest.enc'?2*1024*1024+64:n==='salt.bin'?16:8*1024*1024+64;
function read(file,max){return IO.read(path.dirname(file),path.basename(file),max);}
function describe(file,n){const b=read(file,limit(n));return {name:n,bytes:b.length,sha256:hash(b)};}
function media(dir){const r=IO.root(dir),names=fs.readdirSync(r).sort();if(names.length>1202||names.some(n=>!name(n)))throw Error('recovery_bundle_invalid_files');let bytes=0;return names.map(n=>{const file=path.join(r,n),stat=fs.lstatSync(file);if(!stat.isFile()||stat.isSymbolicLink()||stat.size>limit(n))throw Error('recovery_bundle_invalid_files');bytes+=stat.size;if(bytes>131*1024*1024)throw Error('recovery_bundle_size');const e=describe(file,n);if(e.bytes!==stat.size)throw Error('recovery_bundle_source_changed');return e;});}
function copy(file,dir,e){const b=read(file,limit(e.name));if(b.length!==e.bytes||hash(b)!==e.sha256)throw Error('recovery_bundle_source_changed');IO.write(dir,e.name,b);const result=describe(path.join(dir,e.name),e.name);if(result.sha256!==e.sha256||result.bytes!==e.bytes)throw Error('recovery_bundle_copy_failed');}
module.exports={hash,name,limit,read,describe,media,copy};
