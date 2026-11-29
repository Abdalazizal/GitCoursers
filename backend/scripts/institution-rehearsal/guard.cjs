'use strict';
const M=require('../institution-recovery/manifest.cjs');
const C=require('../../functions/institution_readiness/contract.cjs');
function guard({target,inst,source,env,confirmation}){
 M.project(target);C.institution(inst);
 if(!/^demo-shca-[a-z0-9-]+$/.test(target)||target===source||env.GCLOUD_PROJECT!==target||env.GOOGLE_CLOUD_PROJECT!==target||! /^(127\.0\.0\.1|localhost):[1-9][0-9]{0,4}$/.test(env.FIRESTORE_EMULATOR_HOST||'')||Number(env.FIRESTORE_EMULATOR_HOST.split(':')[1])>65535||confirmation!==`REHEARSE:${target}:${inst}`)throw Error('recovery_rehearsal_not_isolated');
}
module.exports={guard};
