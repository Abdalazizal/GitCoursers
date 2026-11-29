'use strict';
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {logger}=require('firebase-functions');
const {sweepObjects,sweepRecords}=require('./academy_competency_reconcile.cjs');
exports.academyCompetencyEvidenceReconcile=onSchedule({
  schedule:'every 60 minutes',timeZone:'Etc/UTC',region:'us-central1',
  maxInstances:1,timeoutSeconds:180,memory:'256MiB'},async()=>{
  const result=await sweepObjects({db:getFirestore(),storage:getStorage(),
    bucketName:process.env.COMPETENCY_EVIDENCE_BUCKET||getStorage().bucket().name,
    quarantineBucket:process.env.COMPETENCY_QUARANTINE_BUCKET,
    stamp:()=>FieldValue.serverTimestamp(),
    log:(message,detail)=>logger.warn(message,detail)});
  logger.info('Competency storage reconciliation',result);
  const records=await sweepRecords({db:getFirestore(),storage:getStorage(),
    bucketName:process.env.COMPETENCY_EVIDENCE_BUCKET||getStorage().bucket().name,
    stamp:()=>FieldValue.serverTimestamp(),
    log:(message,detail)=>logger.warn(message,detail)});
  logger.info('Competency evidence metadata reconciliation',records);
});
