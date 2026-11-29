'use strict';
// Iterative, deterministic dependency waves; no recursive stack use.
function order(nodes){
  const incoming=new Map(),out=new Map(),missing=new Map();
  for(const [id,n] of nodes){incoming.set(id,0);if(n.unknown.length)missing.set(id,[...n.unknown]);for(const d of n.dependencies){if(!nodes.has(d)){if(!missing.has(id))missing.set(id,[]);missing.get(id).push(d);continue;}incoming.set(id,incoming.get(id)+1);if(!out.has(d))out.set(d,[]);out.get(d).push(id);}}
  let wave=[...incoming].filter(([id,v])=>v===0&&!missing.has(id)).map(([id])=>id).sort(),waves=[],ordered=new Set();
  while(wave.length){waves.push(wave);const next=[];for(const id of wave){ordered.add(id);for(const child of out.get(id)||[]){incoming.set(child,incoming.get(child)-1);if(incoming.get(child)===0&&!missing.has(child))next.push(child);}}wave=next.sort();}
  return {waves,missing:Object.fromEntries(missing),blocked:[...nodes.keys()].filter(k=>!ordered.has(k)).sort()};
}
module.exports={order};
