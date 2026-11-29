'use strict';
const R=require('./academy_learning_delivery_record.cjs');
const P=require('./academy_learning_delivery_policy.cjs');
const Pref=require('./academy_learning_delivery_preferences.cjs');
const Lease=require('./academy_learning_delivery_lease.cjs');
const Inbox=require('./academy_learning_inbox_transaction.cjs');
async function authorize({db,ref,job,user,at}){
  if(!user||user.uid!==job.recipientUid||user.disabled||!user.emailVerified||user.customClaims?.institutionId!==job.institutionId||!['student','teacher','admin'].includes(user.customClaims?.role))return 'account_untrusted';
  return db.runTransaction(async tx=>{const s=await tx.get(ref);if(!s.exists)return 'lease_lost';const live=R.check(s.data(),ref.id);if(!Lease.matches(live,job)||live.readyAtMs<=at)return 'lease_lost';if(live.expiresAtMs<=at)return 'expired';const root=db.collection('institutions').doc(live.institutionId),policy=await P.read(tx,root),pref=await Pref.read(tx,root,live.recipientUid);if(!P.allowed(policy,user.customClaims.role,live.channel,live.createdAtMs))return 'policy_disabled';if(!Pref.consent(pref,live.channel,live.createdAtMs,user))return 'consent_missing';const notice=await Inbox.verifiedRow(tx,root,live.noticeId,live.recipientUid);if(notice.eventType==='calendarReminder')return 'calendar_separate';if(notice.status!=='unread')return 'already_read';return null;});
}
module.exports={authorize};
