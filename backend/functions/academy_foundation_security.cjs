'use strict';
const {txAll}=require('./tx_all.cjs');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const L=require('./academy_foundation_security_logic.cjs');
function callable(fn){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 try{await verifyLiveAuth(req.auth);return await fn(req.data||{},req.auth);}catch(e){
  if(e instanceof HttpsError)throw e;
  const msg=String(e?.message||'');
  if(/^(invalid_|foundation_)/.test(msg))throw new HttpsError('failed-precondition',msg);
  console.error('foundation security operation failed',e?.code||'unknown');
  throw new HttpsError('internal','foundation_security_operation_failed');
 }
});}
async function audit(uid,action){await getFirestore().collection('foundation_audit').add({actor:uid,action,target:uid,createdAt:FieldValue.serverTimestamp()});}
exports.foundationGetMySecurity=callable(async(_data,auth)=>{
 const uid=L.assertSignedIn(auth);
 const [user,snap]=await txAll([getAuth().getUser(uid),getFirestore().collection('foundation_user_security').doc(uid).get()]);
 return {emailVerified:user.emailVerified,disabled:user.disabled,createdAt:user.metadata.creationTime||null,
  lastSignInAt:user.metadata.lastSignInTime||null,preferences:L.safePreferences(snap.exists?snap.data():null),
  sessionRevokedAfter:user.tokensValidAfterTime||null};
});
exports.foundationUpdateMyPrivacy=callable(async(data,auth)=>{
 const {uid,patch}=L.validatePreferences(data,auth),db=getFirestore();
 const settings=db.collection('foundation_user_security').doc(uid);
 await db.runTransaction(async tx=>{
  const previous=await tx.get(settings),before=L.safePreferences(previous.exists?previous.data():null);
  const changed=Object.keys(patch).filter(k=>before[k]!==patch[k]);
  if(!changed.length)return;
  tx.set(settings,{...patch,updatedAt:FieldValue.serverTimestamp()},{merge:true});
  tx.create(db.collection('foundation_security_events').doc(),{uid,kind:'consent_revised',
   changedKeys:changed,values:Object.fromEntries(changed.map(k=>[k,patch[k]])),
   createdAt:FieldValue.serverTimestamp()});
  tx.create(db.collection('foundation_audit').doc(),{actor:uid,action:'privacy_preferences_changed',
   target:uid,createdAt:FieldValue.serverTimestamp()});
 });
 return {updated:true};
});
exports.foundationRevokeMySessions=callable(async(data,auth)=>{
 const uid=L.validateSessionRevocation(data,auth);
 require('./academy_foundation_identity_logic.cjs').recentAuth(auth);
 // Revoke first, then audit. A failed audit is surfaced rather than falsely claiming a complete workflow.
 await getAuth().revokeRefreshTokens(uid);
 await audit(uid,'own_sessions_revoked');
 return {revoked:true,note:'Refresh tokens revoked. Already-issued ID tokens require server-side revocation verification.'};
});

// Server-owned consent history: the user cannot forge actor or timestamp.
exports.foundationReviseMyConsent=callable(async(data,auth)=>{
 const {uid,patch}=L.validateConsentRevision(data,auth);
 const db=getFirestore();
 const settings=db.collection('foundation_user_security').doc(uid);
 const event=db.collection('foundation_security_events').doc();
 await db.runTransaction(async tx=>{
  const previous=await tx.get(settings);
  const before=L.safePreferences(previous.exists?previous.data():null);
  const after={...before,...patch};
  const changed=Object.keys(patch).filter(k=>before[k]!==after[k]);
  if(!changed.length)return;
  tx.set(settings,{...patch,updatedAt:FieldValue.serverTimestamp()},{merge:true});
  tx.create(event,{uid,kind:'consent_revised',changedKeys:changed,
   // Store only changed boolean values, not user identity or arbitrary notes.
   values:Object.fromEntries(changed.map(k=>[k,after[k]])),createdAt:FieldValue.serverTimestamp()});
  tx.create(db.collection('foundation_audit').doc(),{actor:uid,action:'privacy_preferences_changed',target:uid,createdAt:FieldValue.serverTimestamp()});
 });
 return {updated:true};
});
exports.foundationMySecurityEvents=callable(async(data,auth)=>{
 const {uid,limit,cursor}=L.validateEventPage(data,auth);
 const db=getFirestore();
 let query=db.collection('foundation_security_events').where('uid','==',uid)
  .orderBy('createdAt','desc').limit(limit+1);
 if(cursor){
  const cursorDoc=await db.collection('foundation_security_events').doc(cursor).get();
  if(!cursorDoc.exists||cursorDoc.data().uid!==uid)throw Error('invalid_event_cursor');
  query=query.startAfter(cursorDoc);
 }
 const snapshot=await query.get();
 const docs=snapshot.docs.slice(0,limit);
 return {events:docs.map(d=>({id:d.id,kind:d.data().kind,
  changedKeys:d.data().changedKeys||[],values:d.data().values||{},
  createdAt:d.data().createdAt?.toDate?.()?.toISOString()||null})),
  nextCursor:snapshot.docs.length>limit?docs[docs.length-1].id:null};
});
