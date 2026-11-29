'use strict';
const C=require('./academy_report_trash_contract.cjs');
const T=require('./academy_report_trash_store.cjs');
const S=require('./academy_report_schedule_contract.cjs');
const A=require('./academy_report_archive_store.cjs');
async function change({db,root,p,auth,now,timestamp,verifyActor}){return db.runTransaction(async tx=>{if(!(await tx.get(root)).exists)throw Error('invalid_report_trash_institution');const r=await T.get(root,p.id,tx);if(r.digest!==p.digest)throw Error('report_trash_conflict');const at=now(),ref=T.collection(root).doc(r.id),active=A.collection(root).doc(r.id);if((await tx.get(active)).exists)throw Error('report_trash_conflict');let status,next=null;
if(p.action==='restore'){tx.create(active,r.snapshot);tx.delete(ref);status='restored';}
else if(p.action==='requestPurge'){if(at<r.removedAtMs+C.RECOVERY_MS)throw Error('report_trash_recovery_period');if(r.purge&&r.purge.expiresAtMs>at)throw Error('report_trash_pending');const {digest,...body}=r;next=C.seal({...body,purge:{requestedBy:auth.uid,requestedAtMs:at,expiresAtMs:at+C.APPROVAL_MS,reason:p.reason,actor:S.actor(auth)}});C.validate(next,root.id,r.id);tx.set(ref,next);status='purge_requested';}
else if(p.action==='cancelPurge'){if(!r.purge||r.purge.requestedBy!==auth.uid)throw Error('report_trash_not_requester');const {digest,...body}=r;next=C.seal({...body,purge:null});tx.set(ref,next);status='purge_cancelled';}
else {if(!r.purge||r.purge.expiresAtMs<=at)throw Error('report_trash_approval_expired');if(r.purge.requestedBy===auth.uid)throw Error('report_trash_independent_approval');if(p.approve){await verifyActor(S.liveActor(r.purge.actor));if(r.purge.expiresAtMs<=now())throw Error('report_trash_approval_expired');tx.delete(ref);status='purged';}else{const {digest,...body}=r;next=C.seal({...body,purge:null});tx.set(ref,next);status='purge_rejected';}}
tx.create(db.collection('foundation_audit').doc(),{actor:auth.uid,action:'report_trash_'+status,institutionId:root.id,recordId:r.id,snapshotDigest:r.snapshot.digest,previousDigest:r.digest,purge:r.purge?{requestedBy:r.purge.requestedBy,requestedAtMs:r.purge.requestedAtMs,expiresAtMs:r.purge.expiresAtMs,reason:r.purge.reason}:null,reason:p.reason,createdAtMs:at,createdAt:timestamp()});return {status,id:r.id,item:next?C.summary(next,at):null};});}
module.exports={change};
