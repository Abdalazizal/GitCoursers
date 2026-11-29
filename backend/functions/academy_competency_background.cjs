'use strict';
/** Bounded opt-in resumptions. Never execute under a generic system administrator:
 * reconstruct the ORIGINAL requesting identity from Firebase Auth on each tick.
 */
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Logic=require('./academy_competency_cohort_logic.cjs');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const MAX_JOBS=5,STEPS_PER_JOB=3;
function jobIdentity(user,scan){
  if(!user||!scan||!scan.actorUid||user.uid!==scan.actorUid||
    user.disabled||!user.emailVerified||user.customClaims?.role!=='admin'||
    user.customClaims?.institutionId!==scan.institutionId)
    throw Error('competency_background_identity_revoked');
  const auth={uid:user.uid,token:{role:'admin',institutionId:scan.institutionId,
    email_verified:true}};
  assertTrustedIdentity(user,auth,scan.institutionId);
  return auth;
}
function refFromCandidate(doc){
  const row=doc.data(),parent=doc.ref.parent?.parent;
  if(!parent||parent.parent?.id!=='institutions'||parent.id!==row.institutionId||
     doc.id!==row.recordId||!/^cm_[a-f0-9]{48}$/.test(doc.id)||
     row.status!=='scanning'||row.backgroundEnabled!==true||
     doc.id!==Logic.key(row.courseId,row.competencyId,row.cohortId,row.actorUid))
    throw Error('competency_background_job_integrity_failed');
  return row;
}
async function pause(db,ref,why,stamp){
  const cause=/^[a-z_]{3,80}$/.test(why)?why:'competency_background_paused';
  return db.runTransaction(async tx=>{
    const snap=await tx.get(ref);
    if(!snap.exists)return false;
    const old=snap.data();
    if(!old.backgroundEnabled||old.status!=='scanning')return false;
    Logic.validate(old,ref.id,old.institutionId,old.courseId,old.competencyId,
      old.cohortId,old.actorUid);
    const root=ref.parent.parent;
    const auditRef=root.collection('academy_competency_cohort_scan_audit')
      .doc(`${ref.id}_r${old.revision}`);
    const audit=await tx.get(auditRef);
    const {digest}=require('./academy_training_assignments_logic.cjs');
    if(!audit.exists||audit.data()?.digest!==digest(old))
      throw Error('competency_cohort_scan_audit_failed');
    const next={...old,revision:old.revision+1,backgroundEnabled:false,
      backgroundError:cause,backgroundUpdatedAtUtc:new Date().toISOString()};
    tx.set(ref,{...next,updatedAt:stamp()});
    tx.create(root.collection('academy_competency_cohort_scan_audit')
      .doc(`${ref.id}_r${next.revision}`),{recordId:ref.id,revision:next.revision,
      digest:digest(next),actorUid:old.actorUid,action:'background_pause',
      reason:cause,at:stamp(),schemaVersion:1});
    return true;
  });
}
async function tick({db,fetchUser,stamp=()=>null,now=()=>new Date(),
  log=()=>{},maxJobs=MAX_JOBS,stepsPerJob=STEPS_PER_JOB}){
  if(!Number.isSafeInteger(maxJobs)||maxJobs<1||maxJobs>MAX_JOBS||
    !Number.isSafeInteger(stepsPerJob)||stepsPerJob<1||stepsPerJob>STEPS_PER_JOB)
    throw Error('competency_background_budget_invalid');
  const result=await db.collectionGroup('academy_competency_cohort_scans')
    .where('backgroundEnabled','==',true).limit(maxJobs).get();
  const summary={selected:result.size,advanced:0,completed:0,paused:0,failed:0};
  for(const doc of result.docs){
    let row;
    try{
      row=refFromCandidate(doc);
      const user=await fetchUser(row.actorUid);
      const auth=jobIdentity(user,row);
      for(let i=0;i<stepsPerJob;i++){
        const response=await Cohort.run({db,auth,
          input:{action:'cohortRateAdvance',institutionId:row.institutionId,
            courseId:row.courseId,competencyId:row.competencyId,
            cohortId:row.cohortId,expectedRevision:row.revision},
          serverTimestamp:stamp,now});
        row.revision=response.report.revision;
        summary.advanced++;
        if(response.report.complete){summary.completed++;break;}
      }
    }catch(err){
      const why=String(err?.message||'competency_background_failed');
      log('competency_scan_failed',{reason:why}); // No student data/UID in logs.
      try{if(await pause(db,doc.ref,why,stamp))summary.paused++;}
      catch(e){summary.failed++;log('competency_pause_failed',{reason:String(e?.message||'failed')});}
    }
  }
  return summary;
}
module.exports={tick,jobIdentity,refFromCandidate,pause,MAX_JOBS,STEPS_PER_JOB};
