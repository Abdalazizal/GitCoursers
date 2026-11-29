'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),{verify}=require('./verify.cjs');
function writeReport(o,file){const summary=verify(o);const parent=IO.root(path.dirname(path.resolve(file))),name=path.basename(file);const directory=IO.root(o.directory),relative=path.relative(directory,path.join(parent,name));if(relative===''||(!path.isAbsolute(relative)&&relative!=='..'&&!relative.startsWith('..'+path.sep)))throw Error('recovery_bundle_report_inside_archive');const result={...summary,checkedAt:new Date().toISOString()};const raw=Buffer.from(JSON.stringify(result,null,2));IO.write(parent,name,raw);if(!IO.read(parent,name,16384).equals(raw))throw Error('recovery_bundle_report_failed');return result;}
module.exports={writeReport};
