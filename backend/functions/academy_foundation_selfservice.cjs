'use strict';
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const L=require('./academy_foundation_selfservice_logic.cjs');
function callable(fn){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 try{await verifyLiveAuth(req.auth);return await fn(req.data||{},req.auth);}catch(e){if(e instanceof HttpsError)throw e;
 const message=String(e?.message||'');if(/^(invalid_|foundation_)/.test(message))throw new HttpsError('failed-precondition',message);
 console.error('foundation self-service failure',e?.code||'unknown');throw new HttpsError('internal','foundation_selfservice_failed');}
});}
// Export only the account's own safe identity/preferences snapshot, not a claim of a full GDPR export.
exports.foundationExportMyAccountSummary=callable(async(data,auth)=>{
 const uid=L.validateEmpty(data,auth),db=getFirestore();
 const [user,snapshot]=await Promise.all([getAuth().getUser(uid),db.collection('foundation_user_security').doc(uid).get()]);
 return {generatedAt:new Date().toISOString(),scope:'identity_and_preferences_only',account:L.safeAccountExport(user,snapshot.exists?snapshot.data():null)};
});
// Audit feed is scoped to the authenticated target only.
exports.foundationMyAccountAudit=callable(async(data,auth)=>{
 const {uid,limit,cursor}=L.validatePage(data,auth),db=getFirestore();
 let query=db.collection('foundation_audit').where('target','==',uid).orderBy('createdAt','desc').limit(limit+1);
 if(cursor){const doc=await db.collection('foundation_audit').doc(cursor).get();
  if(!doc.exists||doc.data().target!==uid)throw Error('invalid_selfservice_cursor');query=query.startAfter(doc);}
 const snap=await query.get(),docs=snap.docs.slice(0,limit);
 return {events:docs.map(L.sanitizeAudit),nextCursor:snap.docs.length>limit?docs[docs.length-1].id:null};
});
