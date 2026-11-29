'use strict';
// Durable internal calendar notice, independent of device delivery. No FCM token or text stored.
const N=require('./academy_learning_inbox_logic.cjs');
const I=require('./academy_learning_inbox_transaction.cjs');
const P=require('./academy_calendar_push_logic.cjs');
const Policy=require('./academy_calendar_push_policy.cjs');
const T=require('./academy_daily_schedule_transaction.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const ms=v=>v instanceof Date?v.getTime():typeof v?.toMillis==='function'?v.toMillis():NaN;
async function persist({db,root,jobRef,job,subscriptionRef,role,now}){
  return db.runTransaction(async tx=>{
    const live=await tx.get(jobRef),subSnap=await tx.get(subscriptionRef),p=await Policy.read(tx,root);
    const j=live.exists?live.data():null,sub=subSnap.exists?subSnap.data():null;
    if(!j||j.status!=='sending'||j.leaseToken!==job.leaseToken||j.attempts!==job.attempts||!sub||sub.status!=='active'||sub.ownerUid!==job.ownerUid||sub.institutionId!==root.id||sub.courseId!==job.courseId||sub.weekId!==job.weekId||!Policy.allowed(p,role))return false;
    const input={institutionId:root.id,courseId:job.courseId,weekId:job.weekId},ctx=T.refs(db,root.id);
    const week=await T.validWeek(tx,ctx,input),schedule=await T.validSchedule(tx,ctx,input);
    if(!schedule||schedule.weekRevision!==week.revision||!P.shouldDeliver(j,sub,schedule.plan,schedule.revision,now))return false;
    if(jobRef.id!==job.id||job.id!==P.jobId(root.id,job.ownerUid,job.courseId,job.weekId,job.occurrenceKey,job.sourceRevision)||!Number.isSafeInteger(ms(job.eventStartAt)))throw Error('calendar_inbox_source_invalid');
    // Existing IDs are deterministic across FCM retries; verify the immutable receipt before reuse.
    const id=N.notificationId(job.id,job.sourceRevision,job.ownerUid),ref=root.collection('academy_learning_notifications').doc(id);
    const old=await tx.get(ref);
    if(old.exists){const row=await I.verifiedRow(tx,root,id,job.ownerUid);if(row.eventType!=='calendarReminder'||row.weekId!==job.weekId||row.courseId!==job.courseId||row.eventStartAtMs!==ms(job.eventStartAt))throw Error('calendar_inbox_source_invalid');return true;}
    N.append(tx,root,{recordId:job.id,revision:job.sourceRevision,courseId:L.identifier(job.courseId),cohortId:sub.cohortId||null,weekId:L.identifier(job.weekId),eventStartAtMs:ms(job.eventStartAt)},'calendarReminder',job.ownerUid,'system_scheduler',()=>now,now.toISOString().slice(0,10));
    return true;
  });
}
module.exports={persist};
