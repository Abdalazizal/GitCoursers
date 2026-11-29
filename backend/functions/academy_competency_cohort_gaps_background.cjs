'use strict';
/** V6.52: identity-preserving background rubric gap scanning (opt in only).
 * Background workers never forge administrator rights or reveal pupil records.
 */
const Scan=require('./academy_competency_cohort_gaps_transaction.cjs');
const S=require('./academy_competency_cohort_gaps_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const MAX_JOBS=5,STEPS_PER_JOB=3;
function identity(user,scan){
  if(!user||user.uid!==scan.actorUid||user.disabled||!user.emailVerified||
    user.customClaims?.role!=='admin'||user.customClaims?.institutionId!==scan.institutionId)
    throw Error('cohort_gap_background_identity_revoked');
  const auth={uid:user.uid,token:{role:'admin',institutionId:scan.institutionId,
    email_verified:true}};
  L.assertTrustedIdentity(user,auth,scan.institutionId);
  return auth;
}
function candidate(doc){
  const row=doc.data(),owner=doc.ref.parent?.parent;
  if(!owner||owner.parent?.id!=='institutions'||owner.id!==row.institutionId||
    doc.id!==row.recordId||doc.id!==S.key(row.institutionId,row.courseId,
      row.competencyId,row.cohortId,row.actorUid)||
    row.status!=='scanning'||row.backgroundEnabled!==true)
    throw Error('cohort_gap_background_integrity_failed');
  S.validate(row,doc.id,row.institutionId,row.courseId,row.competencyId,
    row.cohortId,row.actorUid);
  return row;
}
async function pause(db,ref,why,stamp){
  const cause=/^[a-z_]{3,80}$/.test(why)?why:'cohort_gap_background_paused';
  return db.runTransaction(async tx=>{
    const snap=await tx.get(ref);
    if(!snap.exists)return false;
    const row=snap.data();
    if(row.status!=='scanning'||row.backgroundEnabled!==true)return false;
    S.validate(row,ref.id,row.institutionId,row.courseId,row.competencyId,
      row.cohortId,row.actorUid);
    const root=ref.parent.parent,receipts=root.collection('academy_competency_cohort_gap_audit');
    const audit=await tx.get(receipts.doc(`${ref.id}_r${row.revision}`));
    if(!audit.exists||audit.data()?.recordId!==ref.id||
      audit.data()?.revision!==row.revision||audit.data()?.digest!==L.digest(row))
      throw Error('cohort_gap_scan_audit_failed');
    const next={...row,revision:row.revision+1,backgroundEnabled:false,
      backgroundError:cause,backgroundUpdatedAtUtc:new Date().toISOString()};
    tx.set(ref,{...next,updatedAt:stamp()});
    tx.create(receipts.doc(`${ref.id}_r${next.revision}`),{recordId:ref.id,
      revision:next.revision,digest:L.digest(next),actorUid:row.actorUid,
      action:'background_pause',reason:cause,at:stamp()});
    return true;
  });
}
async function tick({db,fetchUser,stamp=()=>null,now=()=>new Date(),
  log=()=>{},maxJobs=MAX_JOBS,stepsPerJob=STEPS_PER_JOB}){
  if(!Number.isSafeInteger(maxJobs)||maxJobs<1||maxJobs>MAX_JOBS||
    !Number.isSafeInteger(stepsPerJob)||stepsPerJob<1||stepsPerJob>STEPS_PER_JOB)
    throw Error('cohort_gap_background_budget_invalid');
  const jobs=await db.collectionGroup('academy_competency_cohort_gap_scans')
    .where('backgroundEnabled','==',true).limit(maxJobs).get();
  const summary={selected:jobs.size,advanced:0,completed:0,paused:0,failed:0};
  for(const doc of jobs.docs){
    try{
      const row=candidate(doc),auth=identity(await fetchUser(row.actorUid),row);
      for(let step=0;step<stepsPerJob;step++){
        const latest=await Scan.run({db,auth,input:{action:'cohortGapAdvance',
          institutionId:row.institutionId,courseId:row.courseId,
          competencyId:row.competencyId,cohortId:row.cohortId,
          expectedRevision:row.revision},serverTimestamp:stamp,now});
        row.revision=latest.report.revision;summary.advanced++;
        if(latest.report.complete){summary.completed++;break;}
      }
    }catch(error){
      const code=String(error?.message||'cohort_gap_background_failed');
      log('cohort_gap_scan_paused',{reason:code});
      try{if(await pause(db,doc.ref,code,stamp))summary.paused++;}
      catch(e){summary.failed++;log('cohort_gap_pause_failed',{reason:String(e?.message||'failed')});}
    }
  }
  return summary;
}
module.exports={tick,identity,candidate,pause,MAX_JOBS,STEPS_PER_JOB};
