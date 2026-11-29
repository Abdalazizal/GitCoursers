'use strict';
/** Revocable opt-in background sweeps. Every step repeats all authorization and data guards. */
const S=require('./academy_prerequisite_cohort_logic.cjs');
const Scan=require('./academy_prerequisite_cohort_transaction.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const MAX_JOBS=5,STEPS=12;
function identity(user,row){
  if(!user||user.uid!==row.actorUid||user.disabled||!user.emailVerified||
    user.customClaims?.role!=='admin'||user.customClaims?.institutionId!==row.institutionId)
    throw Error('prerequisite_background_identity_revoked');
  const auth={uid:user.uid,token:{role:'admin',institutionId:row.institutionId,email_verified:true}};
  L.assertTrustedIdentity(user,auth,row.institutionId);return auth;
}
function candidate(doc){
  const row=doc.data(),root=doc.ref?.parent?.parent;
  if(!root||root.parent?.id!=='institutions'||root.id!==row.institutionId||
    doc.id!==row.recordId||doc.id!==S.key(row.institutionId,row.courseId,row.policyId,
      row.cohortId,row.actorUid)||row.status!=='scanning'||row.backgroundEnabled!==true)
    throw Error('prerequisite_background_integrity_failed');
  return S.validate(row,doc.id,row.institutionId,row.courseId,row.policyId,
    row.cohortId,row.actorUid);
}
async function pause(db,ref,why,stamp,now=()=>new Date()){
  const cause=/^[a-z_]{3,80}$/.test(why)?why:'prerequisite_background_paused';
  return db.runTransaction(async tx=>{
    const snap=await tx.get(ref);if(!snap.exists)return false;
    const row=snap.data();
    if(row.status!=='scanning'||row.backgroundEnabled!==true)return false;
    S.validate(row,ref.id,row.institutionId,row.courseId,row.policyId,row.cohortId,row.actorUid);
    const audit=ref.parent.parent.collection('academy_prerequisite_cohort_audit');
    const receipt=await tx.get(audit.doc(`${ref.id}_r${row.revision}`));
    if(!receipt.exists||receipt.data()?.recordId!==ref.id||
      receipt.data()?.digest!==L.digest(row)||receipt.data()?.revision!==row.revision)
      throw Error('prerequisite_background_audit_failed');
    const next={...row,revision:row.revision+1,backgroundEnabled:false,
      backgroundError:cause,backgroundUpdatedAtUtc:now().toISOString()};
    tx.set(ref,{...next,updatedAt:stamp()});
    tx.create(audit.doc(`${ref.id}_r${next.revision}`),{
      recordId:ref.id,revision:next.revision,digest:L.digest(next),
      action:'background_pause',reason:cause,actorUid:row.actorUid,at:stamp()});
    return true;
  });
}
async function tick({db,fetchUser,stamp=()=>null,now=()=>new Date(),log=()=>{},
  maxJobs=MAX_JOBS,steps=STEPS}){
  if(!Number.isSafeInteger(maxJobs)||maxJobs<1||maxJobs>MAX_JOBS||
    !Number.isSafeInteger(steps)||steps<1||steps>STEPS)
    throw Error('prerequisite_background_budget_invalid');
  const jobs=await db.collectionGroup('academy_prerequisite_cohort_scans')
    .where('backgroundEnabled','==',true).limit(maxJobs).get();
  const summary={selected:jobs.size,advanced:0,completed:0,paused:0,retried:0,failed:0};
  for(const doc of jobs.docs){
    try{
      const row=candidate(doc);
      identity(await fetchUser(row.actorUid),row);
      for(let i=0;i<steps;i++){
        // Revalidate the principal and policy in Scan.run on every transaction.
        const auth=identity(await fetchUser(row.actorUid),row);
        const res=await Scan.run({db,auth,input:{action:'cohortAdvance',
          institutionId:row.institutionId,courseId:row.courseId,policyId:row.policyId,
          cohortId:row.cohortId,expectedRevision:row.revision},serverTimestamp:stamp,now});
        row.revision=res.report.revision;summary.advanced++;
        if(res.report.complete){summary.completed++;break;}
      }
    }catch(err){
      const why=String(err?.message||'prerequisite_background_failed');
      // The user may be advancing concurrently: do not disable jobs for optimistic races.
      if(['revision_conflict','prerequisite_cohort_scan_completed'].includes(why)){
        summary.retried++;continue;
      }
      log('prerequisite_background_error',{reason:why});
      try{if(await pause(db,doc.ref,why,stamp,now))summary.paused++;}
      catch(e){summary.failed++;log('prerequisite_background_pause_failed',{
        reason:String(e?.message||'failed')});}
    }
  }
  return summary;
}
module.exports={identity,candidate,pause,tick,MAX_JOBS,STEPS};
