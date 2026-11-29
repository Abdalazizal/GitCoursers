'use strict';
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const Jobs=require('./academy_curriculum_import_jobs.cjs');
exports.academyCurriculumImportJobTick=onSchedule({
  schedule:'every 1 minutes',timeZone:'Etc/UTC',region:'us-central1',
  timeoutSeconds:90,maxInstances:1},async()=>Jobs.tick({
    db:getFirestore(),fetchUser:uid=>getAuth().getUser(uid),
    stamp:()=>FieldValue.serverTimestamp(),
    log:(name,details)=>console.warn(name,details)}));
