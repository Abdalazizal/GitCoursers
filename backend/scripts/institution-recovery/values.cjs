'use strict';
// Explicit tagged values avoid ambiguity between Firestore values and user maps.
const MAX_DEPTH=24, MAX_KEYS=10000, MAX_STRING=700000;
const fail=()=>{throw Error('recovery_unsupported_value');};
function encode(v,types={},depth=0){
 if(depth>MAX_DEPTH)fail();
 if(v===null)return ['null'];
 if(typeof v==='boolean')return ['bool',v];
 if(typeof v==='string'){if(Buffer.byteLength(v)>MAX_STRING)fail();return ['str',v];}
 if(typeof v==='number'){if(!Number.isFinite(v)||Number.isInteger(v)&&!Number.isSafeInteger(v))fail();return ['num',Object.is(v,-0)?'-0':String(v)];}
 if(Buffer.isBuffer(v)||v instanceof Uint8Array){if(v.byteLength>MAX_STRING)fail();return ['bytes',Buffer.from(v).toString('base64')];}
 if(types.Timestamp&&v instanceof types.Timestamp)return ['time',v.seconds,v.nanoseconds];
 if(types.GeoPoint&&v instanceof types.GeoPoint)return ['geo',v.latitude,v.longitude];
 if(Array.isArray(v)){if(v.length>MAX_KEYS)fail();return ['arr',v.map(x=>encode(x,types,depth+1))];}
 if(v&&[Object.prototype,null].includes(Object.getPrototypeOf(v))){const keys=Object.keys(v).sort();if(keys.length>MAX_KEYS)fail();return ['map',keys.map(k=>{if(!k||Buffer.byteLength(k)>1500||/^__.*__$/.test(k))fail();return [k,encode(v[k],types,depth+1)];})];}
 // References, vectors and unknown SDK values are not silently converted.
 fail();
}
function decode(v,types={},depth=0){
 if(depth>MAX_DEPTH||!Array.isArray(v))fail();const [tag,x,y]=v;
 switch(tag){
 case 'null':if(v.length===1)return null;break;
 case 'bool':if(v.length===2&&typeof x==='boolean')return x;break;
 case 'str':if(v.length===2&&typeof x==='string'&&Buffer.byteLength(x)<=MAX_STRING)return x;break;
 case 'num':if(v.length===2&&typeof x==='string'){const n=Number(x);if(Number.isFinite(n)&&(!Number.isInteger(n)||Number.isSafeInteger(n))&&(x===String(n)||x==='-0'))return n;}break;
 case 'bytes':if(v.length===2&&typeof x==='string'&&x.length<=Math.ceil(MAX_STRING/3)*4){const b=Buffer.from(x,'base64');if(b.length<=MAX_STRING&&b.toString('base64')===x)return b;}break;
 case 'time':if(v.length===3&&Number.isSafeInteger(x)&&x>=-62135596800&&x<=253402300799&&Number.isInteger(y)&&y>=0&&y<1e9&&types.Timestamp)return new types.Timestamp(x,y);break;
 case 'geo':if(v.length===3&&typeof x==='number'&&typeof y==='number'&&Number.isFinite(x)&&Number.isFinite(y)&&Math.abs(x)<=90&&Math.abs(y)<=180&&types.GeoPoint)return new types.GeoPoint(x,y);break;
 case 'arr':if(v.length===2&&Array.isArray(x)&&x.length<=MAX_KEYS)return x.map(a=>decode(a,types,depth+1));break;
 case 'map':if(v.length===2&&Array.isArray(x)&&x.length<=MAX_KEYS){const result=Object.create(null);let prev=null;for(const pair of x){if(!Array.isArray(pair)||pair.length!==2||typeof pair[0]!=='string'||!pair[0]||Buffer.byteLength(pair[0])>1500||/^__.*__$/.test(pair[0])||(prev!==null&&prev>=pair[0]))fail();prev=pair[0];result[prev]=decode(pair[1],types,depth+1);}return result;}break;
 }fail();
}
module.exports={encode,decode};
