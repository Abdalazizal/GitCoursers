'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getMessaging}=require('firebase-admin/messaging');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_calendar_push_transaction.cjs');
const Policy=require('./academy_calendar_push_policy.cjs');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
exports.foundationCalendarPushPolicy=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{try{await verifyLiveAuth(req.auth);return await Policy.run({db:getFirestore(),auth:req.auth,input:req.data,timestamp:()=>FieldValue.serverTimestamp()});}catch(e){const m=String(e?.message||'');throw new HttpsError('failed-precondition',/^(invalid_calendar_|calendar_push_)[a-z_]+$/.test(m)?m:'calendar_push_policy_failed');}});
exports.academyCalendarPush=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async req=>{
  try{
    if(!req.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(req.auth.uid);
    checkInstitutionSession(req.auth,user);
    assertTrustedIdentity(user,req.auth,req.data?.institutionId);
    const args={db:getFirestore(),input:req.data||{},auth:req.auth};
    switch(req.data?.action){
      case 'policy':return await Policy.run({...args,input:{institutionId:req.data.institutionId,action:'get'},admin:false});
      case 'register':return await T.register(args);
      case 'unregister':return await T.unregister(args);
      case 'listDevices':return await T.list(args);
      case 'removeDevice':return await T.removeRecord(args);
      case 'subscribe':return await T.subscribe(args);
      default:throw Error('calendar_push_action_invalid');
    }
  }catch(e){const msg=String(e?.message||'calendar_push_failed');
    throw new HttpsError('failed-precondition',/^[a-z][a-z0-9_]{2,90}$/.test(msg)?msg:'calendar_push_failed');}
});
exports.academyCalendarMaterializeReminders=onSchedule({schedule:'every 60 minutes',
  region:'us-central1',timeZone:'Etc/UTC',timeoutSeconds:540,maxInstances:1},async()=>{
  await T.materialize({db:getFirestore(),hours:24});
});
exports.academyCalendarDeliverReminders=onSchedule({schedule:'every 1 minutes',
  region:'us-central1',timeZone:'Etc/UTC',timeoutSeconds:180,maxInstances:1},async()=>{
  await T.dispatch({db:getFirestore(),messaging:getMessaging(),authApi:getAuth()});
});
exports.foundationCalendarDeliveryMonitor=onCall({region:'us-central1',enforceAppCheck:true,maxInstances:5},async req=>{
  try{await verifyLiveAuth(req.auth);return await require('./academy_calendar_delivery_monitor.cjs').monitor({db:getFirestore(),auth:req.auth,input:req.data});}
  catch(e){const msg=String(e?.message||'');throw new HttpsError('failed-precondition',/^(invalid_calendar_|calendar_monitor_)[a-z_]+$/.test(msg)?msg:'calendar_monitor_failed');}
});
