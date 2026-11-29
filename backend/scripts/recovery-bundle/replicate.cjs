'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),P=require('./plan.cjs'),V=require('./verify.cjs'),C=require('./create.cjs');
function options(o){const directory=IO.root(o.directory);const verified=V.verify({...o,directory});const destination=path.join(IO.root(path.dirname(path.resolve(o.destination))),path.basename(o.destination));
 const relative=path.relative(directory,destination);if(relative===''||(!path.isAbsolute(relative)&&relative!=='..'&&!relative.startsWith('..'+path.sep)))throw Error('recovery_bundle_overlapping_paths');
 return {verified,options:{...o,academic:path.join(directory,'academic.shcaenc'),media:path.join(directory,'media'),destination}};
}
function preview(o){const x=options(o),p=P.preview(x.options);if(p.bundleDigest!==x.verified.bundleDigest)throw Error('recovery_bundle_source_changed');return p;}
function replicate(o,approval){const x=options(o),p=P.preview(x.options);if(p.bundleDigest!==x.verified.bundleDigest||p.approval!==approval)throw Error('recovery_bundle_stale_approval');return C.create(x.options,approval);}
module.exports={preview,replicate};
