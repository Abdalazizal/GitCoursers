'use strict';
const G=require('./academy_foundation_governance_policy.cjs');
const L=require('./academy_foundation_incident_logic.cjs');
const N=require('./academy_foundation_incident_notifications.cjs');
const SYSTEM='system_incident_escalation';
const cursorRef=db=>db.collection('foundation_policies').doc('incident_escalation_cursor');
function eligible(row,policy,now){return policy.autoEscalation&&['open','in_review'].includes(row.status)&&Number.isSafeInteger(row.dueAtMs)&&row.dueAtMs>0&&row.dueAtMs<=now-policy.graceMinutes*60000&&row.escalatedDueAtMs!==row.dueAtMs;}
async function escalateOne({db,id,now,timestamp}){
 const ref=db.collection('foundation_incidents').doc(id);
 return db.runTransaction(async tx=>{const policy=G.fromSnapshot(await tx.get(G.ref(db))),snap=await tx.get(ref);
  if(!snap.exists||!eligible(snap.data(),policy,now))return false;
  const before=snap.data(),reason='Automatic deadline escalation under governance policy';
  const next={...L.nextReviewAction(before,{expectedRevision:before.revision,action:'escalate',reason},SYSTEM,now),escalationSource:'automatic'};
  tx.set(ref,next);
  N.appendEscalation(tx,db,id,next,timestamp);
  tx.create(db.collection(`foundation_incidents/${id}/history`).doc(String(next.revision)),L.historyEvent('escalate',next,SYSTEM,now,reason,before));
  tx.create(db.collection('foundation_audit').doc(),{actor:SYSTEM,action:'institutional_incident_auto_escalate',target:id,revision:next.revision,policyRevision:policy.revision,before:L.reviewDetails(before),after:L.reviewDetails(next),reason,createdAt:timestamp()});return true;
 });
}
function validCursor(value){return value&&Number.isSafeInteger(value.dueAtMs)&&value.dueAtMs>0&&typeof value.id==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(value.id)&&!/^__.*__$/.test(value.id);}
// Bounded rotating scan: no starvation from already escalated or closed rows. A failed item is retried on a later rotation.
async function runBatch({db,documentId,now=Date.now(),timestamp,onError=()=>{}}){
 const policy=G.fromSnapshot(await G.ref(db).get());if(!policy.autoEscalation)return {enabled:false,scanned:0,escalated:0,failed:0};
 const checkpoint=cursorRef(db),saved=await checkpoint.get(),cursor=saved.exists?saved.data():null;
 const cutoff=now-policy.graceMinutes*60000;
 let q=db.collection('foundation_incidents').where('dueAtMs','>',0).where('dueAtMs','<=',cutoff).orderBy('dueAtMs').orderBy(documentId);
 if(validCursor(cursor))q=q.startAfter(cursor.dueAtMs,cursor.id);
 const page=await q.limit(100).get();let escalated=0,failed=0;
 for(const doc of page.docs){try{if(await escalateOne({db,id:doc.id,now,timestamp}))escalated++;}catch(err){failed++;onError(doc.id,err);}}
 const last=page.docs.at(-1);
 const next=page.size===100&&last?{dueAtMs:last.data().dueAtMs,id:last.id}:{};
 await checkpoint.set({...next,updatedAt:timestamp()});return {enabled:true,scanned:page.size,escalated,failed};
}
module.exports={eligible,escalateOne,runBatch,validCursor,SYSTEM};
