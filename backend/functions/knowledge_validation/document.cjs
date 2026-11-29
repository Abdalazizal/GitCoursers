'use strict';
const F=require('./fields.cjs');
const optional=(r,k,f)=>F.optional(r,k,f);
// The old wire format accepted minimal records. Preserve that compatibility,
// but reject malformed optional fields and malformed nested revisions.
function document(d){if(!F.obj(d)||!F.text(d.id,120,1)||d.schemaVersion!==1||!F.text(d.title,180,1)||!F.text(d.markdown,100000)||!F.tags(d.tags)||!Array.isArray(d.revisions)||d.revisions.length>20)throw Error('invalid_snapshot');
 if(!optional(d,'version',F.version)||!optional(d,'folder',F.folder)||!optional(d,'sourceRef',v=>F.text(v,1000))||!optional(d,'archived',v=>typeof v==='boolean')||!optional(d,'status',v=>v===null||['draft','saved','review','shared'].includes(v))||!optional(d,'editor',v=>v===null||F.text(v,60))||!optional(d,'createdAt',F.date)||!optional(d,'updatedAt',F.date)||(d.createdAt&&d.updatedAt&&Date.parse(d.updatedAt)<Date.parse(d.createdAt)))throw Error('invalid_snapshot');
 const versions=new Set();for(const r of d.revisions){if(!F.obj(r)||!F.version(r.version)||!F.version(d.version)||r.version>=d.version||versions.has(r.version)||!F.text(r.title,180,1)||!F.text(r.markdown,100000)||!F.folder(r.folder)||!F.tags(r.tags)||!F.text(r.sourceRef,1000)||!F.date(r.updatedAt)||!optional(r,'editor',v=>v===null||F.text(v,60)))throw Error('invalid_snapshot');versions.add(r.version);}
}
module.exports={document};
