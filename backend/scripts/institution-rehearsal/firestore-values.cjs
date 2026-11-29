'use strict';
const V=require('../institution-recovery/values.cjs');
// Convert tagged values to SDK-compatible plain maps; do not silently coerce
// unsupported Firestore shapes. Define own properties to avoid prototype setters.
function convert(v,types,depth=0,inArray=false){
 if(depth>20)throw Error('recovery_rehearsal_depth');
 if(Array.isArray(v)){if(inArray)throw Error('recovery_rehearsal_nested_array');return v.map(x=>convert(x,types,depth+1,true));}
 if(v&&Object.getPrototypeOf(v)===null){const o={};for(const k of Object.keys(v)){Object.defineProperty(o,k,{value:convert(v[k],types,depth+1,false),enumerable:true,writable:true,configurable:true});}return o;}
 return v;
}
function decode(row,types){const value=V.decode(row.value,types);if(!value||Object.getPrototypeOf(value)!==null)throw Error('recovery_rehearsal_invalid_map');return convert(value,types);}
module.exports={decode,convert};
