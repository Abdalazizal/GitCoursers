'use strict';
/** Audited withdrawal and bounded server-side deletion of private portfolios.
 * No browser may delete or edit Cloud Storage evidence directly.
 * A grace interval makes in-flight uploads and signed preview links expire
 * before bytes are deleted and a quota slot is released.
 */
const E=require('./academy_competency_evidence_logic.cjs');
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const MIN_GRACE_MS=15*60*1000,MAX_JOBS=15;
const CANCELABLE=new Set(['reserved','uploaded','rejected']);
function collections(root){return {items:root.collection('academy_competency_evidence'),
  audit:root.collection('academy_competency_evidence_audit'),
  quotas:root.collection('academy_competency_evidence_quotas')};}
async function verified(tx,root,id,inst,course,skill,cohort){
  const r=collections(root),snap=await tx.get(r.items.doc(id));
  if(!snap.exists)throw Error('competency_evidence_not_found');
  const row=E.expect(snap.data(),id,inst,course,skill,cohort);
  const audit=await tx.get(r.audit.doc(`${id}_r${row.revision}`));
  if(!audit.exists||audit.data()?.recordId!==id||
    audit.data()?.revision!==row.revision||audit.data()?.digest!==E.digest(row))
    throw Error('competency_evidence_audit_failed');
  return row;
}
function save(tx,root,old,next,stamp,actor,action){
  const r=collections(root);
  tx.set(r.items.doc(old.recordId),{...next,createdAt:old.createdAt,updatedAt:stamp()});
  tx.create(r.audit.doc(`${old.recordId}_r${next.revision}`),{
    recordId:old.recordId,revision:next.revision,digest:E.digest(next),
    actorUid:actor,action,at:stamp()});
}
async function cancel({db,input,auth,serverTimestamp,now=()=>new Date()}){
  if(!input||JSON.stringify(input).length>1200)throw Error('invalid_competency_evidence_request');
  const inst=L.identifier(input.institutionId,L.INST),course=G.id(input.courseId),
    skill=G.id(input.competencyId),cohort=G.id(input.cohortId),id=String(input.evidenceId||'');
  if(!E.EVIDENCE.test(id)||L.member(auth,inst)!=='student')throw Error('permission_denied');
  const root=db.collection('institutions').doc(inst);
  return db.runTransaction(async tx=>{
    const old=await verified(tx,root,id,inst,course,skill,cohort);
    if(old.studentUid!==auth.uid)throw Error('permission_denied');
    if(!CANCELABLE.has(old.status))throw Error('competency_evidence_withdrawal_denied');
    L.revision(input.expectedRevision,old.revision);
    const next={...old,status:'delete_pending',revision:old.revision+1,
      cancelRequestedAtUtc:now().toISOString(),cancelRequestedBy:auth.uid};
    save(tx,root,old,next,serverTimestamp,auth.uid,'evidence_cancel_requested');
    return {item:E.publicRow(next),deletionAfterMinutes:15,
      notice:'file_hidden_immediately_and_deleted_after_grace_period'};
  });
}
function candidate(doc){
  const row=doc.data(),root=doc.ref.parent?.parent;
  if(!root||root.parent?.id!=='institutions'||root.id!==row.institutionId||
    doc.ref.parent.id!=='academy_competency_evidence'||doc.id!==row.recordId||
    !L.INST.test(root.id)||!E.EVIDENCE.test(doc.id)||
    row.status!=='delete_pending'||!Number.isSafeInteger(row.revision)||
    typeof row.cancelRequestedAtUtc!=='string'||
    !Number.isFinite(Date.parse(row.cancelRequestedAtUtc))||
    !E.HASH.test(row.sha256||''))throw Error('competency_evidence_cleanup_integrity_failed');
  return {root,row};
}
function due(row,now){return now.getTime()-Date.parse(row.cancelRequestedAtUtc)>=MIN_GRACE_MS;}
async function finish({db,storage,doc,stamp,now}){
  const {root,row}=candidate(doc),inst=root.id,id=doc.id;
  const latest=await db.runTransaction(async tx=>{
    const fresh=await verified(tx,root,id,inst,row.courseId,row.competencyId,row.cohortId);
    if(fresh.status!=='delete_pending'||fresh.legalHold===true||
      fresh.revision!==row.revision||!due(fresh,now()))
      throw Error('competency_evidence_cleanup_conflict');
    return fresh;
  });
  // Ignore missing files: a failed/interrupted upload may never have created one.
  // Recheck the audit and revision *after* deletion; failed transactions remain
  // pending and are safe to retry without decrementing the quota twice.
  await storage.bucket().file(E.path(latest)).delete({ignoreNotFound:true});
  return db.runTransaction(async tx=>{
    const fresh=await verified(tx,root,id,inst,row.courseId,row.competencyId,row.cohortId);
    if(fresh.status!=='delete_pending'||fresh.revision!==latest.revision)
      throw Error('competency_evidence_cleanup_conflict');
    const quotaId=E.quotaKey(row.courseId,row.competencyId,row.cohortId,
      row.criterionId,row.studentUid),r=collections(root),quotaRef=r.quotas.doc(quotaId);
    const qs=await tx.get(quotaRef);
    if(!qs.exists)throw Error('competency_evidence_quota_integrity_failed');
    const quota=qs.data();
    if(quota.recordId!==quotaId||quota.studentUid!==fresh.studentUid||
      quota.courseId!==fresh.courseId||quota.competencyId!==fresh.competencyId||
      quota.cohortId!==fresh.cohortId||quota.criterionId!==fresh.criterionId||
      !Number.isSafeInteger(quota.reservedCount)||quota.reservedCount<1||
      quota.reservedCount>20)throw Error('competency_evidence_quota_integrity_failed');
    tx.set(quotaRef,{...quota,reservedCount:quota.reservedCount-1,
      totalReservations:quota.totalReservations??quota.reservedCount,
      updatedAt:stamp()});
    const next={...fresh,status:'cancelled',revision:fresh.revision+1,
      filename:'[deleted]',description:'',reviewReason:'',
      cancelledAtUtc:now().toISOString()};
    save(tx,root,fresh,next,stamp,'system_retention_worker','evidence_bytes_deleted');
    return next;
  });
}
async function sweep({db,storage,stamp=()=>null,now=()=>new Date(),log=()=>{},maxJobs=MAX_JOBS}){
  if(!Number.isSafeInteger(maxJobs)||maxJobs<1||maxJobs>MAX_JOBS)
    throw Error('competency_evidence_cleanup_budget_invalid');
  const page=await db.collectionGroup('academy_competency_evidence')
    .where('status','==','delete_pending').orderBy('cancelRequestedAtUtc')
    .limit(maxJobs).get();
  const result={selected:page.docs.length,deleted:0,notDue:0,failed:0};
  for(const doc of page.docs){
    try{
      const {row}=candidate(doc);
      if(!due(row,now())){result.notDue++;continue;}
      await finish({db,storage,doc,stamp,now});result.deleted++;
    }catch(err){result.failed++;
      log('competency_evidence_cleanup_failed',{reason:String(err?.message||'failed')});
    }
  }
  return result;
}
module.exports={cancel,verified,save,candidate,due,finish,sweep,MIN_GRACE_MS,MAX_JOBS};
