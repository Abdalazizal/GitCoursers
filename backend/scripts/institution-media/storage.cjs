'use strict';
const C=require('./contract.cjs');
async function inventory(bucket,inst){const prefix=`academy_lesson_assets/${inst}/`,items=[];let query={prefix,maxResults:100,autoPaginate:false};const tokens=new Set();while(query){const [files,next,response]=await bucket.getFiles(query);for(const f of files){const m=f.metadata;items.push({name:f.name,generation:String(m.generation??''),size:Number(m.size)});if(items.length>C.MAX_OBJECTS)throw Error('media_limit');}const token=next?.pageToken??response?.nextPageToken;if(!token)break;if(tokens.has(token))throw Error('media_inventory_stalled');tokens.add(token);query={prefix,maxResults:100,autoPaginate:false,pageToken:token};}return items;}
// Pin generation and request stored bytes, not a decompressed representation.
function open(bucket,name,generation){return bucket.file(name,{generation:C.generation(generation)}).createReadStream({decompress:false,validation:'crc32c'});}
module.exports={inventory,open};
