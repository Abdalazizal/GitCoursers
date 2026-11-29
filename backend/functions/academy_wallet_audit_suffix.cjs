'use strict';
// Recheck only an append-only suffix of an already verified ledger. Never
// extend the original full-audit lifetime or accept a client-supplied cursor.
const {createHash}=require('node:crypto');
const W=require('./academy_participation_wallet.cjs');
const LIMIT=200;
const keys=['points','assignmentCount','quizCount','revision'];
async function check({tx,root,uid,job,profile}){
 const start=job.computed.revision,delta=profile.revision-start;
 if(delta<1||delta>LIMIT)return null;
 const {events}=W.refs(root,uid);
 const page=await tx.get(events.orderBy('walletRevision','asc').startAfter(start).limit(LIMIT+1));
 if(page.size!==delta||page.docs.length!==delta)return null;
 const total={...job.computed},proof=[];
 for(const [i,d] of page.docs.entries()){
  let r;try{r=W.validateEvent(d.data(),d.id,root.id,uid);}catch{return null;}
  if(r.walletRevision!==start+i+1)return null;
  total.revision++;total.points+=r.points;total[r.kind==='assignment'?'assignmentCount':'quizCount']++;
  proof.push([d.id,r.walletRevision,r.kind,r.activityId,r.courseId,r.lessonId,r.evidenceId,r.evidenceRevision,r.points,r.policyRevision,r.policySource??null,r.origin??null,r.awardedAtMs]);
 }
 if(!keys.every(k=>total[k]===profile[k]))return null;
 return {total,checked:delta,digest:createHash('sha256').update(JSON.stringify([root.id,uid,job.digest,proof])).digest('hex')};
}
module.exports={LIMIT,check};
