'use strict';
const CAL=require('./academy_calendar_sync_logic.cjs');
const MAX_SUBS=500,MAX_JOBS_PER_RUN=3000;
function subscriptionId(inst,uid,courseId,weekId){return CAL.digest([CAL.id(inst),CAL.id(uid),CAL.id(courseId),CAL.id(weekId)]).slice(0,56);}
function deviceId(inst,uid,device){if(typeof device!=='string'||device.length>120||!/^[A-Za-z0-9_-]+$/.test(device))throw Error('push_device_invalid');
  return CAL.digest([CAL.id(inst),CAL.id(uid),device]).slice(0,56);}
function jobId(inst,uid,courseId,weekId,key,revision){return CAL.digest([inst,uid,courseId,weekId,key,revision]).slice(0,56);}
function buildJobs(subscription,plan,week,courseId,weekId,revision,now=new Date(),hours=24){
  if(subscription.status!=='active'||!Number.isSafeInteger(revision)||revision<1)return [];
  if(!Number.isFinite(hours)||hours<1||hours>72)throw Error('push_window_invalid');
  const until=now.getTime()+hours*3600000;
  const occurrences=CAL.occurrences(plan,week,courseId,weekId),jobs=[];
  for(const item of occurrences){
    const original=plan.exceptions.find(e=>e.date===item.day),day=(new Date(item.day+'T00:00:00Z').getUTCDay()+6)%7;
    const slot=(original?(original.closed?[]:original.slots):plan.days[day].slots).find(x=>x.id===item.slotId);
    if(!slot)continue;
    const seconds=slot.reminderBeforeSeconds??0;
    if(!Number.isSafeInteger(seconds)||seconds<0||seconds>86400)throw Error('push_reminder_invalid');
    const due=Date.parse(item.start)-seconds*1000;
    if(due<now.getTime()||due>until)continue;
    jobs.push({id:jobId(subscription.institutionId,subscription.ownerUid,courseId,weekId,item.key,revision),
      institutionId:subscription.institutionId,ownerUid:subscription.ownerUid,
      courseId,weekId,sourceRevision:revision,occurrenceKey:item.key,slotId:item.slotId,
      eventStartAt:new Date(item.start),dueAt:new Date(due),status:'queued',attempts:0,
      title:'تذكير بموعد أكاديمي',body:'لديك نشاط مقرر في جدولك المعتمد'});
  }
  return jobs;
}
function shouldDeliver(job,subscription,plan,revision,now){
  if(!job||!subscription||subscription.status!=='active'||
    job.status!=='sending'||job.sourceRevision!==revision||plan.mode!=='published')return false;
  const t=now.getTime(),due=job.dueAt instanceof Date?job.dueAt.getTime():job.dueAt.toMillis();
  if(t<due||t>due+30*60000)return false; // no stale half-hour-old pushes
  return true;
}
function leaseReady(job,now){const t=now.getTime();return job.status==='queued'&&
  (job.retryAt==null||(job.retryAt instanceof Date?job.retryAt.getTime():job.retryAt.toMillis())<=t)&&
  (job.attempts||0)<4;}
module.exports={MAX_SUBS,MAX_JOBS_PER_RUN,subscriptionId,deviceId,jobId,
  buildJobs,shouldDeliver,leaseReady};
