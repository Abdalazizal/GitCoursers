'use strict';
const fs=require('node:fs');
function read(file,max){const before=fs.lstatSync(file);if(!before.isFile()||before.isSymbolicLink())throw Error('archive_size');const fd=fs.openSync(file,fs.constants.O_RDONLY|(fs.constants.O_NOFOLLOW||0)|(fs.constants.O_NONBLOCK||0));try{const stat=fs.fstatSync(fd);if(!stat.isFile()||stat.dev!==before.dev||stat.ino!==before.ino||stat.size!==before.size||stat.size>max)throw Error('archive_size');const chunks=[];let size=0;const buffer=Buffer.alloc(65536);while(true){const n=fs.readSync(fd,buffer,0,buffer.length,null);if(!n)break;size+=n;if(size>max)throw Error('archive_size');chunks.push(Buffer.from(buffer.subarray(0,n)));}const end=fs.fstatSync(fd);if(size!==stat.size||end.size!==stat.size||end.mtimeMs!==stat.mtimeMs||end.ctimeMs!==stat.ctimeMs)throw Error('archive_size');return new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(chunks));}finally{fs.closeSync(fd);}}
// Exclusive creation; an interrupted output is never mistaken for a valid
// encrypted archive (authentication fails). Inputs and existing outputs stay untouched.
function writeNew(file,raw){const fd=fs.openSync(file,'wx',0o600);try{fs.writeFileSync(fd,raw,{encoding:'utf8'});fs.fsyncSync(fd);}finally{fs.closeSync(fd);}}
module.exports={read,writeNew};
