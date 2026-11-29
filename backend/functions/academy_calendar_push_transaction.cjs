'use strict';
const CAL=require('./academy_calendar_sync_logic.cjs');
const {randomUUID}=require('node:crypto');
const P=require('./academy_calendar_push_logic.cjs');
const T=require('./academy_daily_schedule_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const A=require('./academy_training_assignments_transaction.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const S=require('./academy_daily_schedule_logic.cjs');
const W=require('./academy_week_control_logic.cjs');
function root(db,inst){CAL.id(inst);return db.collection('institutions').doc(inst);}
async function authorizeSubscriber(db,input,auth){
  const inst=CAL.id(input.institutionId),courseId=CAL.id(input.courseId),weekId=CAL.id(input.weekId);
  L.member(auth,inst,['teacher','admin','student']);
  const r=root(db,inst),ctx=T.refs(db,inst);
  if(auth.token.role==='student'){
    const cohort=CAL.id(input.cohortId);
    await db.runTransaction(async tx=>{
      const anc=await C.courseAncestry(tx,r,inst,courseId);
      await A.learner(tx,{root:r},auth,anc,cohort);
      const week=await T.validWeek(tx,ctx,{institutionId:inst,courseId,weekId});
      if(week.week.mode==='archived'||week.week.mode==='hidden')throw Error('push_week_not_eligible');
      const schedule=await T.validSchedule(tx,ctx,{institutionId:inst,courseId,weekId});
      if(!schedule||schedule.plan.mode!=='published'||schedule.weekRevision!==week.revision)
        throw Error('push_schedule_not_published');
    });
  }else{
    const plan=await T.list({db,input:{institutionId:inst,courseId,weekId},auth});
    if(!plan.plan||plan.plan.mode!=='published'||plan.needsReview)
      throw Error('push_schedule_not_published');
  }
  return {inst,courseId,weekId};
}
const Device=require('./academy_calendar_device_binding.cjs');
const Policy=require('./academy_calendar_push_policy.cjs');
const Inbox=require('./academy_calendar_inbox_bridge.cjs');
const {register,unregister,list,removeRecord}=Device;
async function subscribe({db,input,auth,now=()=>new Date()}){
  const inst=CAL.id(input.institutionId),courseId=CAL.id(input.courseId),weekId=CAL.id(input.weekId);
  L.member(auth,inst,['teacher','admin','student']);
  // Opting out never requires the course to still be published or enrolled.
  if(input.enabled===true){const p=await db.runTransaction(tx=>Policy.read(tx,root(db,inst)));if(!Policy.allowed(p,auth.token.role))throw Error('calendar_push_disabled');await authorizeSubscriber(db,input,auth);}
  const ref=root(db,inst).collection('academy_calendar_push_subscriptions')
    .doc(P.subscriptionId(inst,auth.uid,courseId,weekId));
  if(input.enabled===true){
    const subscription={institutionId:inst,ownerUid:auth.uid,courseId,weekId,
      cohortId:auth.token.role==='student'?input.cohortId:null,
      status:'active',updatedAt:new Date()};
    await ref.set(subscription);
    const ctx=T.refs(db,inst),source={institutionId:inst,courseId,weekId};
    const rec=await db.runTransaction(async tx=>{const week=await T.validWeek(tx,ctx,source);
      const schedule=await T.validSchedule(tx,ctx,source);
      if(!schedule||schedule.weekRevision!==week.revision)throw Error('push_schedule_stale');
      return {plan:schedule.plan,week:week.week,revision:schedule.revision};});
    const jobs=P.buildJobs(subscription,rec.plan,rec.week,courseId,weekId,rec.revision,now(),24);
    for(const job of jobs){const jobRef=db.collection('academy_calendar_push_jobs').doc(job.id);
      if(!(await jobRef.get()).exists)await jobRef.create(job).catch(e=>{if(e.code!==6)throw e;});}
    return {subscribed:true,remindersQueued:jobs.length};
  }
  if(input.enabled===false){await ref.set({institutionId:inst,ownerUid:auth.uid,
    courseId,weekId,status:'disabled',updatedAt:new Date()},{merge:true});
    return {subscribed:false};}
  throw Error('push_subscription_action_invalid');
}
/** Bound weekly 24-hour materialisation; scheduler rechecks all source revisions. */
async function materialize({db,now=new Date(),hours=24}){
  const snapshot=await db.collectionGroup('academy_calendar_push_subscriptions')
    .where('status','==','active').limit(P.MAX_SUBS+1).get();
  if(snapshot.size>P.MAX_SUBS)throw Error('push_subscription_page_limit');
  let count=0;let batch=db.batch(),writes=0;
  for(const doc of snapshot.docs){
    const sub=doc.data(),inst=CAL.id(sub.institutionId);
    const ctx=T.refs(db,inst),input={institutionId:inst,courseId:sub.courseId,weekId:sub.weekId};
    const record=await db.runTransaction(async tx=>{
      const week=await T.validWeek(tx,ctx,input);
      const schedule=await T.validSchedule(tx,ctx,input);
      if(!schedule||schedule.weekRevision!==week.revision)return null;
      return {plan:schedule.plan,week:week.week,revision:schedule.revision};
    }).catch(()=>null);
    if(!record)continue;
    const jobs=P.buildJobs(sub,record.plan,record.week,sub.courseId,sub.weekId,record.revision,now,hours);
    for(const job of jobs){
      const jobRef=db.collection('academy_calendar_push_jobs').doc(job.id);
      // Firestore create() is idempotent with deterministic job IDs, and does
      // not reset an already delivered job to queued.
      const exists=await jobRef.get();if(exists.exists)continue;
      batch.create(jobRef,job);writes++;count++;
      if(count>P.MAX_JOBS_PER_RUN)throw Error('push_job_limit');
      if(writes>=400){await batch.commit();batch=db.batch();writes=0;}
    }
  }
  if(writes)await batch.commit();
  return {materialized:count,subscriptions:snapshot.size};
}
const millis=v=>v instanceof Date?v.getTime():typeof v?.toMillis==='function'?v.toMillis():NaN;
async function claim(db,jobRef,now=new Date()){
  return db.runTransaction(async tx=>{
    const snap=await tx.get(jobRef),job=snap.exists?snap.data():null;
    if(!job||!P.leaseReady(job,now)||!Number.isFinite(millis(job.dueAt))||millis(job.dueAt)>now.getTime())return null;
    const next={status:'sending',attempts:(job.attempts||0)+1,leaseAt:now,leaseToken:randomUUID()};
    tx.update(jobRef,next);
    return {...job,...next};
  });
}
async function finalize(db,ref,job,patch){return db.runTransaction(async tx=>{const s=await tx.get(ref);if(!s.exists)return false;const r=s.data();if(r.status!=='sending'||r.leaseToken!==job.leaseToken||r.attempts!==job.attempts)return false;tx.update(ref,{...patch,leaseToken:null});return true;});}
async function recoverExpiredLeases(db,now=new Date()){
  const olderThan=new Date(now.getTime()-5*60000);
  const stale=await db.collection('academy_calendar_push_jobs')
    .where('status','==','sending').where('leaseAt','<=',olderThan)
    .orderBy('leaseAt').limit(50).get();
  for(const doc of stale.docs){
    await db.runTransaction(async tx=>{const snap=await tx.get(doc.ref),row=snap.exists?snap.data():null;
      if(!row||row.status!=='sending'||!Number.isFinite(millis(row.leaseAt))||millis(row.leaseAt)>olderThan.getTime())return;
      tx.update(doc.ref,{status:row.attempts>=4?'failed':'queued',retryAt:now,
        leaseToken:null,lastFailure:'delivery_lease_expired_retry_may_duplicate'});
    });
  }
  return stale.size;
}
async function dispatch({db,messaging,authApi,now=new Date()}){
  await recoverExpiredLeases(db,now);
  const jobs=await db.collection('academy_calendar_push_jobs')
    .where('status','==','queued').where('dueAt','<=',now).orderBy('dueAt').limit(100).get();
  let sent=0,skipped=0,retrying=0;
  for(const doc of jobs.docs){
    const job=await claim(db,doc.ref,now);if(!job)continue;
    const src=root(db,job.institutionId),subscriptionRef=src.collection('academy_calendar_push_subscriptions')
      .doc(P.subscriptionId(job.institutionId,job.ownerUid,job.courseId,job.weekId));
    try{
      const subSnap=await subscriptionRef.get(),sub=subSnap.exists?subSnap.data():null;
      if(!sub||sub.institutionId!==job.institutionId||sub.ownerUid!==job.ownerUid){
        if(await finalize(db,doc.ref,job,{status:'skipped_owner_mismatch',finishedAt:now}))skipped++;continue;}
      const user=await authApi.getUser(job.ownerUid);
      const roles=user.customClaims||{};
      if(user.disabled||!user.emailVerified||roles.institutionId!==job.institutionId||
        !['student','teacher','admin'].includes(roles.role)){
        if(await finalize(db,doc.ref,job,{status:'skipped_account_untrusted',finishedAt:now}))skipped++;continue;}
      const acting={uid:job.ownerUid,token:{...roles,email_verified:user.emailVerified}};
      const data={institutionId:job.institutionId,courseId:job.courseId,weekId:job.weekId,cohortId:sub.cohortId};
      try{await authorizeSubscriber(db,data,acting);}
      catch{if(await finalize(db,doc.ref,job,{status:'skipped_access_revoked',finishedAt:now}))skipped++;continue;}
      const ctx=T.refs(db,job.institutionId),input={institutionId:job.institutionId,
        courseId:job.courseId,weekId:job.weekId};
      const current=await db.runTransaction(async tx=>{
        const week=await T.validWeek(tx,ctx,input);
        const schedule=await T.validSchedule(tx,ctx,input);
        return schedule&&schedule.weekRevision===week.revision?{plan:schedule.plan,
          revision:schedule.revision}:null;
      });
      if(!current||!P.shouldDeliver(job,sub,current.plan,current.revision,now)){
        if(await finalize(db,doc.ref,job,{status:'skipped_stale',finishedAt:now}))skipped++;continue;
      }
      const policy=await db.runTransaction(tx=>Policy.read(tx,src));
      if(!Policy.allowed(policy,roles.role)){if(await finalize(db,doc.ref,job,{status:'skipped_policy_disabled',finishedAt:now}))skipped++;continue;}
      const stored=await Inbox.persist({db,root:src,jobRef:doc.ref,job,subscriptionRef,role:roles.role,now});
      if(!stored){if(await finalize(db,doc.ref,job,{status:'skipped_stale',finishedAt:now}))skipped++;continue;}
      const tokens=await Device.tokens({db,inst:job.institutionId,uid:job.ownerUid});
      const latestSub=await subscriptionRef.get();
      if(!latestSub.exists||latestSub.data().status!=='active'){if(await finalize(db,doc.ref,job,{status:'skipped_access_revoked',finishedAt:now}))skipped++;continue;}
      if(tokens.length===0){if(await finalize(db,doc.ref,job,{status:'skipped_no_device',finishedAt:now}))skipped++;continue;}
      const result=await messaging.sendEachForMulticast({tokens,
        notification:{title:job.title,body:job.body},
        data:{kind:'academy_schedule_reminder'},
        android:{priority:'high'},webpush:{headers:{Urgency:'normal'}}});
      if(result.failureCount>0&&result.successCount===0){
        if(await finalize(db,doc.ref,job,{status:job.attempts>=4?'failed':'queued',
          retryAt:new Date(now.getTime()+Math.min(job.attempts*60000,300000)),
          lastFailure:'fcm_all_tokens_failed'}))retrying++;
      }else{if(await finalize(db,doc.ref,job,{status:'sent',finishedAt:now,successCount:result.successCount,
        failureCount:result.failureCount}))sent++;}
    }catch(error){
      if(await finalize(db,doc.ref,job,{status:job.attempts>=4?'failed':'queued',
        retryAt:new Date(now.getTime()+Math.min(job.attempts*60000,300000)),
        lastFailure:'temporary_delivery_failure'}))retrying++;
    }
  }
  return {sent,skipped,retrying};
}
module.exports={root,authorizeSubscriber,register,unregister,list,removeRecord,subscribe,materialize,claim,finalize,recoverExpiredLeases,dispatch};
