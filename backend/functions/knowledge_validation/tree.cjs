'use strict';
// Bound all JSON including extension fields before canonicalization. This is
// iterative, so adversarial nesting cannot exhaust the JS call stack.
const MAX_DEPTH=24, MAX_NODES=120000, MAX_KEYS=128, MAX_KEY_LENGTH=160;
function validateTree(root,code='invalid'){
 const stack=[[root,0]];let nodes=0;
 while(stack.length){const [v,depth]=stack.pop();if(++nodes>MAX_NODES||depth>MAX_DEPTH)throw Error(code);
  if(v===null||typeof v==='string'||typeof v==='boolean')continue;
  if(typeof v==='number'){if(!Number.isFinite(v)||Number.isInteger(v)&&!Number.isSafeInteger(v))throw Error(code);continue;}
  if(!v||typeof v!=='object')throw Error(code);
  if(Array.isArray(v)){if(v.length>MAX_NODES-nodes-stack.length)throw Error(code);for(let i=v.length-1;i>=0;i--)stack.push([v[i],depth+1]);}
  else {const proto=Object.getPrototypeOf(v);if(proto!==Object.prototype&&proto!==null)throw Error(code);const keys=Object.keys(v);if(keys.length>MAX_KEYS||keys.length>MAX_NODES-nodes-stack.length)throw Error(code);for(const k of keys){if(k.length>MAX_KEY_LENGTH||k==='__proto__')throw Error(code);stack.push([v[k],depth+1]);}}
 }
 return root;
}
function canonical(v){validateTree(v);return sort(v);}
function sort(v){if(Array.isArray(v))return v.map(sort);if(v&&typeof v==='object')return Object.fromEntries(Object.keys(v).sort().map(k=>[k,sort(v[k])]));return v;}
module.exports={validateTree,canonical,MAX_DEPTH,MAX_NODES,MAX_KEYS};
