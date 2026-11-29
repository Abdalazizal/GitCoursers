'use strict';
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {logger}=require('firebase-functions');
const {tick}=require('./academy_prerequisite_unlock_notifications.cjs');
exports.academyPrerequisiteUnlockTick=onSchedule({schedule:'every 10 minutes',
  region:'us-central1',timeZone:'Etc/UTC',maxInstances:1,timeoutSeconds:180,
  memory:'512MiB'},async()=>{
  const result=await tick({db:getFirestore(),fetchUser:uid=>getAuth().getUser(uid),
    serverTimestamp:()=>FieldValue.serverTimestamp(),
    log:(event,error)=>logger.warn(event,error)});
  logger.info('Prerequisite unlock notifications',result);
  if(result.failed)throw Error('prerequisite_unlock_tick_partial_failure');
});
