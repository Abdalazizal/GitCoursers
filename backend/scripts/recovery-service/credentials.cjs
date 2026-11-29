'use strict';
const path=require('node:path'),fs=require('node:fs'),IO=require('../institution-media-backup/io.cjs'),{readText}=require('./config.cjs');
function read(env){const directory=env.CREDENTIALS_DIRECTORY;if(typeof directory!=='string'||!path.isAbsolute(directory))throw Error('recovery_service_credentials_directory');const root=IO.root(directory);
 const load=name=>{const file=path.join(root,name),stat=fs.lstatSync(file);if(!stat.isFile()||stat.isSymbolicLink()||(process.platform!=='win32'&&(stat.mode&0o077)!==0))throw Error('recovery_service_credentials_permissions');const value=readText(file,1024);if(value.length<12||value.length>128||/[\x00\r\n]/.test(value))throw Error('recovery_invalid_password');return value;};
 const password=load('bundle-academic'),mediaPassword=load('bundle-media');if(password===mediaPassword)throw Error('recovery_service_distinct_credentials');return {password,mediaPassword};}
module.exports={read};
