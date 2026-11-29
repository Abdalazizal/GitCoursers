'use strict';
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {logger}=require('firebase-functions');
const {sweep}=require('./academy_competency_evidence_retention.cjs');
exports.academyCompetencyEvidenceCleanup=onSchedule({
  schedule:'every 10 minutes',timeZone:'Etc/UTC',region:'us-central1',
  maxInstances:1,timeoutSeconds:120,memory:'256MiB'},async()=>{
  const result=await sweep({db:getFirestore(),storage:getStorage(),
    stamp:()=>FieldValue.serverTimestamp(),log:(message,detail)=>logger.warn(message,detail)});
  logger.info('Competency evidence retention sweep',result);
  if(result.failed)logger.warn('Competency evidence cleanup retained pending retries',
    {failed:result.failed});
});
