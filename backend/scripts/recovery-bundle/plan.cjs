'use strict';
const fs=require('node:fs'),path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs'),{inspect}=require('./inspect.cjs');
function location(out){const parent=IO.root(path.dirname(path.resolve(out))),name=path.basename(out);if(!/^[A-Za-z0-9_-]{1,80}$/.test(name))throw Error('recovery_bundle_invalid_destination');return path.join(parent,name);}
function prepare(o){const destination=location(o.destination),media=IO.root(o.media),academic=path.join(IO.root(path.dirname(path.resolve(o.academic))),path.basename(o.academic));
 const within=(a,b)=>{const r=path.relative(a,b);return r===''||(!path.isAbsolute(r)&&r!=='..'&&!r.startsWith('..'+path.sep));};
 if(within(media,destination)||within(destination,media)||within(destination,academic)||within(media,academic))throw Error('recovery_bundle_overlapping_paths');
 const {receipt,summary}=inspect({...o,academic,media});
 const approval=digest({destination,academic,media,receipt});
 return {receipt,summary,approval,destination,academic,media};
}
function preview(o){const p=prepare(o);return {...p.summary,scope:'academic_media_bundle_preview_v1',approval:p.approval,deletes:0};}
module.exports={prepare,preview};
