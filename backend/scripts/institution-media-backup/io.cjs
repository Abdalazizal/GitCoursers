'use strict';
const fs=require('node:fs'),path=require('node:path');
function newDir(dir){fs.mkdirSync(dir,{mode:0o700});return fs.realpathSync(dir);}
function root(dir){const stat=fs.lstatSync(dir);if(!stat.isDirectory()||stat.isSymbolicLink())throw Error('media_backup_directory_invalid');return fs.realpathSync(dir);}
function file(dir,name){if(!/^[A-Za-z0-9_.-]{1,150}$/.test(name)||name==='.'||name==='..')throw Error('media_backup_filename_invalid');return path.join(dir,name);}
function write(dir,name,bytes){const fd=fs.openSync(file(dir,name),'wx',0o600);try{fs.writeFileSync(fd,bytes);fs.fsyncSync(fd);}finally{fs.closeSync(fd);}}
function read(dir,name,max){const p=file(dir,name),stat=fs.lstatSync(p);if(!stat.isFile()||stat.isSymbolicLink()||stat.size>max)throw Error('media_backup_file_invalid');const fd=fs.openSync(p,fs.constants.O_RDONLY|(fs.constants.O_NOFOLLOW||0)|(fs.constants.O_NONBLOCK||0));try{const s=fs.fstatSync(fd);if(!s.isFile()||s.size>max||s.ino!==stat.ino||s.dev!==stat.dev)throw Error('media_backup_file_invalid');const b=Buffer.alloc(s.size);let n=0;while(n<b.length){const count=fs.readSync(fd,b,n,b.length-n,n);if(count===0)throw Error('media_backup_file_changed');n+=count;}const end=fs.fstatSync(fd);if(end.size!==s.size||end.mtimeMs!==s.mtimeMs||end.ctimeMs!==s.ctimeMs)throw Error('media_backup_file_changed');return b;}finally{fs.closeSync(fd);}}
function exactFiles(dir,names){const actual=fs.readdirSync(dir).sort(),expected=[...names].sort();if(actual.length!==expected.length||actual.some((x,i)=>x!==expected[i]))throw Error('media_backup_files_mismatch');}
module.exports={newDir,root,write,read,exactFiles};
