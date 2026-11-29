'use strict';
const fs=require('node:fs'),path=require('node:path'),IO=require('../institution-media-backup/io.cjs');
function inside(a,b){const r=path.relative(a,b);return r===''||(!path.isAbsolute(r)&&r!=='..'&&!r.startsWith('..'+path.sep));}
function destination(out,roots){const absolute=path.resolve(out),parent=IO.root(path.dirname(absolute)),name=path.basename(absolute);if(!/^[A-Za-z0-9_-]{1,80}$/.test(name))throw Error('recovery_stage_invalid_destination');const target=path.join(parent,name);
 for(const item of roots){const root=IO.root(item);if(inside(root,target)||inside(target,root))throw Error('recovery_stage_overlapping_paths');}
 // lstat catches dangling symlinks, too. No resumption or overwrite.
 try{fs.lstatSync(target);throw Error('recovery_stage_destination_exists');}catch(e){if(e.code!=='ENOENT')throw e;}
 return target;
}
module.exports={destination,inside};
