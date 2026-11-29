'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),P=require('../recovery-replica/paths.cjs'),{audit}=require('./audit.cjs');
function writeReport(o,file){const {from,to}=P.roots(o.primary,o.replica),dir=IO.root(path.dirname(path.resolve(file)));const inside=(a,b)=>{const p=path.relative(a,b);return p===''||(!path.isAbsolute(p)&&p!=='..'&&!p.startsWith('..'+path.sep));};if(inside(from,dir)||inside(to,dir))throw Error('recovery_bundle_report_inside_archive');const report=audit(o),raw=Buffer.from(JSON.stringify(report,null,2)),name=path.basename(file);IO.write(dir,name,raw);if(!IO.read(dir,name,65536).equals(raw))throw Error('recovery_bundle_report_failed');return report;}
module.exports={writeReport};
