'use strict';
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {logger}=require('firebase-functions');
const {tick}=require('./academy_competency_cohort_gaps_background.cjs');
exports.academyCompetencyGapBackgroundTick=onSchedule({
  schedule:'every 1 minutes',timeZone:'Etc/UTC',region:'us-central1',
  maxInstances:1,timeoutSeconds:120,memory:'512MiB'},async()=>{
  const result=await tick({db:getFirestore(),fetchUser:uid=>getAuth().getUser(uid),
    stamp:()=>FieldValue.serverTimestamp(),
    log:(message,detail)=>logger.warn(message,detail)});
  logger.info('Cohort gap background tick',result);
  if(result.failed)throw Error('cohort_gap_background_pause_failed');
});
