'use strict';
// A conservative single-line three-way merge. Each side must be expressible
// as one contiguous replacement and the two changed ranges must have an
// unchanged grapheme between them. This is not CRDT or arbitrary text OT.
const MAX=4096;
function segment(value){if(typeof value!=='string'||value.length>MAX||value.includes('\n'))throw Error('conflict');return Array.from(new Intl.Segmenter(undefined,{granularity:'grapheme'}).segment(value),x=>x.segment);}
function change(base,next){let start=0,end=base.length,tail=next.length;while(start<end&&start<tail&&base[start]===next[start])start++;while(end>start&&tail>start&&base[end-1]===next[tail-1]){end--;tail--;}return {start,end,items:next.slice(start,tail)};}
function merge(base,local,remote){if(local===remote||remote===base)return local;if(local===base)return remote;const b=segment(base),x=change(b,segment(local)),y=change(b,segment(remote));const [a,c]=[x,y].sort((v,w)=>v.start-w.start);if(a.end>=c.start)throw Error('conflict');return [...b.slice(0,a.start),...a.items,...b.slice(a.end,c.start),...c.items,...b.slice(c.end)].join('');}
module.exports={merge,MAX};
