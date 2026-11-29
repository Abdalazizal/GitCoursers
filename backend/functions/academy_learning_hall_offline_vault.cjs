'use strict';
// Server-side reference implementation for an encrypted media cache. Not a DRM system.
const {randomBytes,createCipheriv,createDecipheriv,createHash}=require('node:crypto');
const {checkLease}=require('./academy_learning_hall_offline_lease_logic.cjs');
const HASH=/^[a-f0-9]{64}$/;
const MAX_CHUNK=8*1024*1024;
function digest(bytes){return createHash('sha256').update(bytes).digest('hex');}
function encryptChunk(plain,{key,assetSha256,chunkIndex}){
 if(!Buffer.isBuffer(plain)||plain.length===0||plain.length>MAX_CHUNK||!Buffer.isBuffer(key)||key.length!==32||!HASH.test(assetSha256)||!Number.isSafeInteger(chunkIndex)||chunkIndex<0)throw Error('invalid_offline_chunk');
 const iv=randomBytes(12);const aad=Buffer.from(JSON.stringify([assetSha256,chunkIndex]));
 const cipher=createCipheriv('aes-256-gcm',key,iv);cipher.setAAD(aad);
 const encrypted=Buffer.concat([cipher.update(plain),cipher.final()]);
 return {version:1,assetSha256,chunkIndex,iv:iv.toString('base64'),tag:cipher.getAuthTag().toString('base64'),data:encrypted.toString('base64'),plainSha256:digest(plain)};
}
function decryptChunk(record,{key,lease,context,nowMs}){
 if(checkLease(lease,context,nowMs).allowed!==true)throw Error('offline_lease_denied');
 if(!record||record.version!==1||!HASH.test(record.assetSha256)||record.assetSha256!==context.assetSha256||!Number.isSafeInteger(record.chunkIndex)||record.chunkIndex<0||!Buffer.isBuffer(key)||key.length!==32)throw Error('invalid_offline_chunk');
 const exact=(v,n)=>{if(typeof v!=='string'||!/^([A-Za-z0-9+/]{4})*([A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(v))throw Error('invalid_offline_encoding');const b=Buffer.from(v,'base64');if(n!==undefined&&b.length!==n)throw Error('invalid_offline_encoding');return b;};
 const iv=exact(record.iv,12),tag=exact(record.tag,16),encrypted=exact(record.data);
 if(encrypted.length===0||encrypted.length>MAX_CHUNK)throw Error('invalid_offline_chunk');
 const dec=createDecipheriv('aes-256-gcm',key,iv);dec.setAAD(Buffer.from(JSON.stringify([record.assetSha256,record.chunkIndex])));dec.setAuthTag(tag);
 let plain;try{plain=Buffer.concat([dec.update(encrypted),dec.final()]);}catch{throw Error('offline_integrity_failed');}
 if(digest(plain)!==record.plainSha256)throw Error('offline_integrity_failed');return plain;
}
// A pure quota planner; caller must persist deletions and clear corresponding encryption keys.
function planQuota({entries,requestedBytes,quotaBytes,protectedIds=[]}){
 if(!Array.isArray(entries)||!Array.isArray(protectedIds)||!Number.isSafeInteger(requestedBytes)||requestedBytes<0||!Number.isSafeInteger(quotaBytes)||quotaBytes<0||requestedBytes>quotaBytes)throw Error('invalid_offline_quota');
 const protectedSet=new Set(protectedIds),seen=new Set();let used=0;
 for(const e of entries){if(!e||typeof e.id!=='string'||!e.id||seen.has(e.id)||!Number.isSafeInteger(e.bytes)||e.bytes<0||!Number.isSafeInteger(e.lastAccessMs)||e.lastAccessMs<0)throw Error('invalid_offline_entry');seen.add(e.id);used+=e.bytes;if(!Number.isSafeInteger(used))throw Error('invalid_offline_quota');}
 const evict=[];
 for(const e of [...entries].filter(e=>!protectedSet.has(e.id)).sort((a,b)=>a.lastAccessMs-b.lastAccessMs||a.id.localeCompare(b.id))){if(used+requestedBytes<=quotaBytes)break;evict.push(e.id);used-=e.bytes;}
 if(used+requestedBytes>quotaBytes)throw Error('offline_quota_insufficient');
 return {evict,remainingBytes:quotaBytes-used-requestedBytes};
}
module.exports={encryptChunk,decryptChunk,planQuota,MAX_CHUNK};
