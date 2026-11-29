'use strict';
const crypto=require('node:crypto');
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
function publicKey(encoded){try{if(typeof encoded!=='string'||encoded.length>256||!/^[A-Za-z0-9+/]+={0,2}$/.test(encoded))throw Error();const bytes=Buffer.from(encoded,'base64');if(bytes.toString('base64')!==encoded)throw Error();const key=crypto.createPublicKey({key:bytes,format:'der',type:'spki'});if(key.asymmetricKeyType!=='ed25519')throw Error();return {key,keyId:sha(key.export({type:'spki',format:'der'}))};}catch(_){throw Error('certificate_signing_not_configured');}}
function signer(encoded,pem){const pub=publicKey(encoded);try{const key=crypto.createPrivateKey(pem);if(key.asymmetricKeyType!=='ed25519'||sha(crypto.createPublicKey(key).export({type:'spki',format:'der'}))!==pub.keyId)throw Error();return {...pub,privateKey:key};}catch(_){throw Error('certificate_signing_not_configured');}}
// Deployment secret may be a legacy PEM or a bounded JSON map of key IDs to PEMs.
function privatePem(secret,keyId){if(typeof secret!=='string'||secret.length>65536)throw Error('certificate_signing_not_configured');if(secret.trimStart().startsWith('-----BEGIN '))return secret;try{const r=JSON.parse(secret);if(!r||typeof r!=='object'||Array.isArray(r)||Object.keys(r).length>64||!Object.keys(r).every(hex)||!Object.hasOwn(r,keyId)||typeof r[keyId]!=='string')throw Error();return r[keyId];}catch(_){throw Error('certificate_signing_not_configured');}}
module.exports={sha,hex,publicKey,signer,privatePem};
