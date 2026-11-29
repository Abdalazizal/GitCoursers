'use strict';
const F=require('./recovery_fixture.cjs'),{plan}=require('../../scripts/institution-rehearsal/plan.cjs'),{run}=require('../../scripts/institution-rehearsal/run.cjs');
const target='demo-shca-rehearsal',env={GCLOUD_PROJECT:target,GOOGLE_CLOUD_PROJECT:target,FIRESTORE_EMULATOR_HOST:'127.0.0.1:8080'};
function args(m=F.archive(),db=F.stageDb()){return {m,db,inst:F.inst,types:F.types,target,env,confirmation:`REHEARSE:${target}:${F.inst}`,approval:plan(m,F.inst,F.types).approval};}
module.exports={...F,target,env,args,run,plan};
