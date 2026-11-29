'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs');
function exclusiveReport(roots,file,report){
 const dir=IO.root(path.dirname(path.resolve(file))),name=path.basename(file);
 for(const root of roots){const relative=path.relative(IO.root(root),path.join(dir,name));if(relative===''||(!path.isAbsolute(relative)&&relative!=='..'&&!relative.startsWith('..'+path.sep)))throw Error('recovery_bundle_report_inside_archive');}
 const raw=Buffer.from(JSON.stringify(report,null,2));if(raw.length>128*1024)throw Error('recovery_bundle_report_size');IO.write(dir,name,raw);if(!IO.read(dir,name,128*1024).equals(raw))throw Error('recovery_bundle_report_failed');return report;
}
function write(o,file){return exclusiveReport([o.directory,o.targetDirectory],file,require('./plan.cjs').preview(o));}
module.exports={exclusiveReport,write};
