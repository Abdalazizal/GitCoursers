'use strict';
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {getFirestore}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {getAuth}=require('firebase-admin/auth');
const {logger}=require('firebase-functions');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_curriculum_storage_transaction.cjs');
const L=require('./academy_curriculum_storage_logic.cjs');

/** Safely completes already-uploaded pending objects after mobile app closes.
 * Never reads unsent data from a user's disconnected device.
 * Stops when authorization/revision no longer matches.
 */
exports.academyCurriculumStorageRecovery=onSchedule({
  schedule:'every 15 minutes',region:'us-central1',memory:'1GiB',timeoutSeconds:540,
  maxInstances:1,retryCount:0,
},async()=>{
  const db=getFirestore(),bucket=getStorage().bucket();
  const due=new Date(Date.now()-3*60*1000);
  const query=await db.collectionGroup('academy_curriculum_storage_transfers')
    .where('status','==','reserved').where('createdAt','<=',due).limit(12).get();
  let recovered=0,expired=0,skipped=0;
  for(const item of query.docs){
    const row=item.data();
    try{
      if(!row||typeof row.ownerUid!=='string'||typeof row.institutionId!=='string'||
        !item.ref.path.startsWith(`institutions/${row.institutionId}/academy_curriculum_storage_transfers/`))
        {skipped++;continue;}
      const authUser=await getAuth().getUser(row.ownerUid);
      const auth={uid:authUser.uid,token:{email_verified:authUser.emailVerified,
        institutionId:authUser.customClaims?.institutionId,role:authUser.customClaims?.role}};
      assertTrustedIdentity(authUser,auth,row.institutionId);
      const input={institutionId:row.institutionId,transferId:item.id};
      const expiredNow=L.epoch(row.expiresAt)<Date.now();
      if(expiredNow){await T.run({db,bucket,auth,input:{...input,action:'cancel'}});expired++;continue;}
      try{await bucket.file(row.objectPath).getMetadata();}
      catch(_){skipped++;continue;} // browser upload is still pending
      try{await T.run({db,bucket,auth,input:{...input,action:'finish'}});recovered++;}
      catch(e){
        if(/revision_conflict|sync_uploaded_data_mismatch|sync_uploaded_metadata_mismatch|sync_invalid_/.test(String(e.message)))
          {await T.run({db,bucket,auth,input:{...input,action:'cancel'}});expired++;}
        else skipped++;
      }
    }catch(_){skipped++;} // revoked staff cannot be used to write further state
  }
  logger.info('Curriculum private transfer recovery', {recovered,expired,skipped});
});
