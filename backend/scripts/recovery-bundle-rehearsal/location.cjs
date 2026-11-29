'use strict';
const fs=require('node:fs'),path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),{inside}=require('../recovery-bundle-stage/location.cjs');
function location(source,out){const root=IO.root(source),absolute=path.resolve(out),parent=IO.root(path.dirname(absolute)),name=path.basename(absolute);if(!/^[A-Za-z0-9_-]{1,80}$/.test(name))throw Error('recovery_rehearsal_media_path');const dest=path.join(parent,name);if(inside(root,dest)||inside(dest,root))throw Error('recovery_rehearsal_media_overlap');return {root,dest};}
function existing(dest){try{const s=fs.lstatSync(dest);if(!s.isDirectory()||s.isSymbolicLink()||(process.platform!=='win32'&&(s.mode&0o077)!==0))throw Error('recovery_rehearsal_media_private_directory');return true;}catch(e){if(e.code==='ENOENT')return false;throw e;}}
module.exports={location,existing};
