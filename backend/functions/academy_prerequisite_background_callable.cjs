'use strict';
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {logger}=require('firebase-functions');
const {tick}=require('./academy_prerequisite_background.cjs');
exports.academyPrerequisiteBackgroundTick=onSchedule({schedule:'every 1 minutes',
  region:'us-central1',timeZone:'Etc/UTC',maxInstances:1,timeoutSeconds:120,
  memory:'512MiB'},async()=>{
  const result=await tick({db:getFirestore(),fetchUser:uid=>getAuth().getUser(uid),
    stamp:()=>FieldValue.serverTimestamp(),
    log:(message,detail)=>logger.warn(message,detail)});
  logger.info('Prerequisite cohort scan tick',result);
  if(result.failed)throw Error('prerequisite_background_pause_failed');
});
