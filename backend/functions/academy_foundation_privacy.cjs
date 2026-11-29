'use strict';
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const L=require('./academy_foundation_privacy_logic.cjs');
const S=require('./academy_foundation_security_logic.cjs');
function endpoint(fn){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 try{await verifyLiveAuth(req.auth);return await fn(req.data||{},req.auth);}catch(e){
  if(e instanceof HttpsError)throw e;
  const code=String(e?.message||'');
  if(/^(invalid_|foundation_|privacy_)/.test(code))throw new HttpsError('failed-precondition',code);
  console.error('foundation privacy operation failed',e?.code||'unknown');
  throw new HttpsError('internal','foundation_privacy_operation_failed');
 }
});}
function root(auth){S.assertSignedIn(auth);if(auth.token?.platformRoot!==true)throw Error('foundation_root_required');}
async function audit(actor,action,target,detail={}){await getFirestore().collection('foundation_audit').add({actor,action,target,detail,createdAt:FieldValue.serverTimestamp()});}
const collection=()=>getFirestore().collection('foundation_privacy_requests');
exports.foundationSubmitPrivacyRequest=endpoint(async(data,auth)=>{
 const p=L.request(data,auth);const now=Date.now();
 // Transactional active-key reservation prevents concurrent duplicate submissions.
 const db=getFirestore();
 const lock=db.collection('foundation_privacy_active').doc(`${p.uid}_${p.kind}`);
 const ref=collection().doc();
 await db.runTransaction(async tx=>{
  const existing=await tx.get(lock);
  if(existing.exists && existing.data().active===true)throw Error('privacy_request_already_active');
  tx.create(ref,{...p,status:'submitted',createdAtMs:now,updatedAtMs:now});
  tx.set(lock,{active:true,requestId:ref.id,uid:p.uid,kind:p.kind,updatedAtMs:now});
  tx.create(db.collection('foundation_audit').doc(),{actor:p.uid,action:'privacy_request_submitted',target:p.uid,detail:{requestId:ref.id,kind:p.kind},createdAt:FieldValue.serverTimestamp()});
 });
 return {id:ref.id,status:'submitted'};
});
exports.foundationListMyPrivacyRequests=endpoint(async(data,auth)=>{
 const uid=S.assertSignedIn(auth);const p=L.page(data);
 // Sorting in memory avoids requiring a composite index and keeps cursor scoped to user.
 let q=collection().where('uid','==',uid).orderBy('createdAtMs','desc').limit(p.limit);
 if(p.cursor){const cursor=await collection().doc(p.cursor).get();if(!cursor.exists||cursor.data().uid!==uid)throw Error('invalid_privacy_cursor');q=q.startAfter(cursor);}
 const snap=await q.get();return {requests:snap.docs.map(d=>L.sanitize(d.id,d.data())),nextCursor:snap.size===p.limit?snap.docs.at(-1).id:null};
});
exports.foundationListPrivacyRequestsAdmin=endpoint(async(data,auth)=>{
 root(auth);const p=L.page(data);let q=collection().orderBy('createdAtMs','desc').limit(p.limit);
 if(p.cursor){const cursor=await collection().doc(p.cursor).get();if(!cursor.exists)throw Error('invalid_privacy_cursor');q=q.startAfter(cursor);}
 const snap=await q.get();return {requests:snap.docs.map(d=>({uid:d.data().uid,...L.sanitize(d.id,d.data())})),nextCursor:snap.size===p.limit?snap.docs.at(-1).id:null};
});
exports.foundationReviewPrivacyRequest=endpoint(async(data,auth)=>{
 root(auth);const p=L.decision(data,auth);const ref=collection().doc(p.id);const now=Date.now();
 const outcome=await getFirestore().runTransaction(async tx=>{
  const snap=await tx.get(ref);if(!snap.exists)throw Error('privacy_request_not_found');
  const current=snap.data();if(!L.canTransition(current.status,p.status))throw Error('privacy_invalid_transition');
  if(['resolved','rejected'].includes(p.status)){
   const lock=getFirestore().collection('foundation_privacy_active').doc(`${current.uid}_${current.kind}`);
   const active=await tx.get(lock);
   if(active.exists && active.data().requestId===p.id)tx.update(lock,{active:false,updatedAtMs:now});
  }
  tx.update(ref,{status:p.status,decisionReason:p.reason,reviewedBy:auth.uid,updatedAtMs:now});
  tx.create(getFirestore().collection('foundation_audit').doc(),{actor:auth.uid,action:'privacy_request_reviewed',target:current.uid,detail:{requestId:p.id,kind:current.kind,status:p.status},createdAt:FieldValue.serverTimestamp()});
  return {uid:current.uid,kind:current.kind};
 });

 // Resolved means the request has been administratively reviewed; no personal data is automatically erased.
 return {updated:true,status:p.status,automaticDeletion:false};
});
