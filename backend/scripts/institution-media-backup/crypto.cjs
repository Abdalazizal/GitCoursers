'use strict';
const c=require('node:crypto'),C=require('./contract.cjs');
const ITERATIONS=600000,SALT_BYTES=16,NONCE_BYTES=12,TAG_BYTES=16;
const derive=(password,salt)=>c.pbkdf2Sync(C.password(password),salt,ITERATIONS,32,'sha256');
function seal(key,bytes,aad){const nonce=c.randomBytes(NONCE_BYTES),cipher=c.createCipheriv('aes-256-gcm',key,nonce);cipher.setAAD(Buffer.from(aad));const body=Buffer.concat([cipher.update(bytes),cipher.final()]);return Buffer.concat([nonce,cipher.getAuthTag(),body]);}
function open(key,bytes,aad,max){if(!Buffer.isBuffer(bytes)||bytes.length<NONCE_BYTES+TAG_BYTES||bytes.length>max+NONCE_BYTES+TAG_BYTES)throw Error('media_backup_cipher_size');const d=c.createDecipheriv('aes-256-gcm',key,bytes.subarray(0,NONCE_BYTES));d.setAAD(Buffer.from(aad));d.setAuthTag(bytes.subarray(NONCE_BYTES,NONCE_BYTES+TAG_BYTES));let partial;try{partial=d.update(bytes.subarray(NONCE_BYTES+TAG_BYTES));const tail=d.final();const out=Buffer.concat([partial,tail]);tail.fill(0);return out;}finally{partial?.fill(0);}}
const digest=bytes=>c.createHash('sha256').update(bytes).digest('hex');
module.exports={derive,seal,open,digest,SALT_BYTES,OVERHEAD:NONCE_BYTES+TAG_BYTES};
