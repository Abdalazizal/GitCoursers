'use strict';
const {txAll}=require('./tx_all.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {validateEmpty}=require('./academy_foundation_selfservice_logic.cjs');
const L=require('./academy_foundation_identity_logic.cjs');
function call(fn){return onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 try{await verifyLiveAuth(req.auth);return await fn(req.data||{},req.auth);}catch(e){if(e instanceof HttpsError)throw e;if(/^(invalid_|foundation_)/.test(e.message||''))throw new HttpsError('failed-precondition',e.message);throw new HttpsError('internal','foundation_identity_failed');}
});}
exports.foundationIdentityStatus=call(async(data,auth)=>{
 const uid=validateEmpty(data,auth),db=getFirestore();
 const [user,devices]=await txAll([getAuth().getUser(uid),db.collection('foundation_device_inventory').doc(uid).get()]);
 return {emailVerified:user.emailVerified,providers:user.providerData.map(p=>p.providerId),factors:(user.multiFactor?.enrolledFactors||[]).map(f=>({factorId:f.factorId,displayName:f.displayName||null})),devices:devices.data()?.items||[],scope:'registered_inventory_not_active_sessions'};
});
function mutate(mode){return call(async(data,auth)=>{
 const uid=L.recentAuth(auth),input=L.deviceInput(data,mode),db=getFirestore(),ref=db.collection('foundation_device_inventory').doc(uid);
 await db.runTransaction(async tx=>{
 const snap=await tx.get(ref),items=L.updateDevices(snap.data()?.items,input,mode,Date.now());
 tx.set(ref,{items,updatedAt:FieldValue.serverTimestamp()});
 tx.create(db.collection('foundation_audit').doc(),{actor:uid,target:uid,action:mode==='register'?'device_inventory_registered':'device_inventory_removed',createdAt:FieldValue.serverTimestamp()});
 });return {updated:true};
});}
exports.foundationRegisterDevice=mutate('register');
exports.foundationRemoveDevice=mutate('remove');
