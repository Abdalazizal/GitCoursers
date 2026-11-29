'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const STATES=['queued','sending','sent','failed','skipped_owner_mismatch','skipped_account_untrusted','skipped_access_revoked','skipped_stale','skipped_policy_disabled','skipped_no_device'];
async function monitor({db,auth,input,now=new Date()}){
  assertRoot(auth);if(!input||Object.keys(input).length!==1)throw Error('invalid_calendar_monitor_request');
  const inst=L.identifier(input.institutionId,L.INST),base=db.collection('academy_calendar_push_jobs').where('institutionId','==',inst);
  async function count(q){const n=(await q.count().get()).data().count;if(!Number.isSafeInteger(n)||n<0)throw Error('calendar_monitor_invalid_count');return n;}
  const [total,...counts]=await Promise.all([count(base),...STATES.map(s=>count(base.where('status','==',s)))]);
  const classified=counts.reduce((a,b)=>a+b,0);
  const [due,expiredLease,internalNotices]=await Promise.all([count(base.where('status','==','queued').where('dueAt','<=',now)),count(base.where('status','==','sending').where('leaseAt','<=',new Date(now.getTime()-5*60000))),count(db.collection('institutions').doc(inst).collection('academy_learning_notifications').where('eventType','==','calendarReminder'))]);
  return {scope:'institution_calendar_delivery_record_counts',institutionId:inst,observedAtMs:now.getTime(),total,states:Object.fromEntries(STATES.map((s,i)=>[s,counts[i]])),unclassified:Math.max(0,total-classified),consistent:classified<=total,due,expiredLease,internalNotices};
}
module.exports={monitor,STATES};
