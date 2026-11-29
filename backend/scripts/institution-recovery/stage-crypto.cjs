'use strict';
const crypto=require('node:crypto');
function salt(){return crypto.randomBytes(16).toString('hex');}
function key(password,s){if(typeof password!=='string'||password.length<12||password.length>128||typeof s!=='string'||!/^[a-f0-9]{32}$/.test(s))throw Error('recovery_invalid_stage_key');return crypto.pbkdf2Sync(password,Buffer.from(s,'hex'),600000,32,'sha256');}
function check(k,fp){return crypto.createHmac('sha256',k).update(`shca-recovery-stage-v1:${fp}`).digest('hex');}
function seal(k,plain,aad){const nonce=crypto.randomBytes(12),c=crypto.createCipheriv('aes-256-gcm',k,nonce);c.setAAD(Buffer.from(aad));const body=Buffer.concat([c.update(plain,'utf8'),c.final()]);return {nonce:nonce.toString('hex'),tag:c.getAuthTag().toString('hex'),payload:body.toString('base64')};}
function open(k,row,aad){if(typeof row?.nonce!=='string'||!/^[a-f0-9]{24}$/.test(row.nonce)||typeof row.tag!=='string'||!/^[a-f0-9]{32}$/.test(row.tag)||typeof row.payload!=='string'||row.payload.length>940000)throw Error('recovery_invalid_stage_cipher');const body=Buffer.from(row.payload,'base64');if(body.toString('base64')!==row.payload)throw Error('recovery_invalid_stage_cipher');const d=crypto.createDecipheriv('aes-256-gcm',k,Buffer.from(row.nonce,'hex'));d.setAAD(Buffer.from(aad));d.setAuthTag(Buffer.from(row.tag,'hex'));return new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat([d.update(body),d.final()]));}
module.exports={salt,key,check,seal,open};
