'use strict';
const E=require('./crypto.cjs');
async function collect(stream,entry){const bytes=Buffer.alloc(entry.sizeBytes);let n=0;try{for await(const chunk of stream){if(!Buffer.isBuffer(chunk)&&!(chunk instanceof Uint8Array))throw Error('media_backup_stream_invalid');if(n+chunk.length>bytes.length)throw Error('media_backup_size_mismatch');bytes.set(chunk,n);n+=chunk.length;}if(n!==bytes.length||E.digest(bytes)!==entry.sha256)throw Error('media_backup_hash_mismatch');return bytes;}catch(e){bytes.fill(0);throw e;}}
module.exports={collect};
