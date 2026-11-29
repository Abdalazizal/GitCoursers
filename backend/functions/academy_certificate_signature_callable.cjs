'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {defineSecret}=require('firebase-functions/params');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const S=require('./academy_certificate_signature.cjs');
const secret=defineSecret('SHCA_CERTIFICATE_ED25519_PRIVATE_KEY');
function call(fn,signing=false){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:120,...(signing?{secrets:[secret]}:{})},async req=>{try{assertTrustedIdentity(await requireInstitutionSession(req.auth),req.auth,req.data?.institutionId);return await fn({db:getFirestore(),auth:req.auth,input:req.data,publicKeyEncoded:process.env.SHCA_CERTIFICATE_ED25519_PUBLIC_KEY||'',...(signing?{privateKeyPem:secret.value()}:{lookupOwner:async uid=>{try{return await getAuth().getUser(uid);}catch(e){if(e?.code==='auth/user-not-found')return null;throw e;}}}),timestamp:()=>FieldValue.serverTimestamp()});}catch(e){const m=String(e?.message||'');throw new HttpsError(m==='permission_denied'?'permission-denied':'failed-precondition',/^(invalid_certificate_|certificate_)[a-z_]+$/.test(m)?m:'certificate_signature_failed');}});}
exports.academyCreateSignedCertificateGrant=call(S.issue,true);
exports.academyVerifySignedCertificateGrant=call(S.verify);

const Ring=require('./academy_certificate_key_ring.cjs');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
exports.foundationCertificateKeyRing=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{try{await verifyLiveAuth(req.auth);return await Ring.run({db:getFirestore(),auth:req.auth,input:req.data,publicKeyEncoded:process.env.SHCA_CERTIFICATE_ED25519_PUBLIC_KEY||'',timestamp:()=>FieldValue.serverTimestamp()});}catch(e){const m=String(e?.message||'');throw new HttpsError('failed-precondition',/^(invalid_certificate_|certificate_)[a-z_]+$/.test(m)?m:'certificate_key_ring_failed');}});
