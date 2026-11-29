'use strict';
/** Governed dual-control approved-evidence retention. No student deletion. */
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const E=require('./academy_competency_evidence_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const P=require('./academy_competency_cohort_transaction.cjs');
const R=require('./academy_competency_evidence_retention.cjs');
const Rubric=require('./academy_competency_rubric_transaction.cjs');
const MIN_APPROVED_MS=365*24*60*60*1000;
const REASON_MIN=20;
function reason(v){if(typeof v!=='string'||v.trim().length<REASON_MIN||v.length>500||
  /[\x00-\x1f]/.test(v))throw Error('retention_justification_required');return v.trim();}
function requestId(evidenceId){if(!E.EVIDENCE.test(evidenceId))throw Error('invalid_competency_evidence_id');
  return `ret_${evidenceId}`;}
async function assertUnreferenced(tx,root,row){
  const query=root.collection('academy_competency_rubric_assessments')
    .where('studentUid','==',row.studentUid)
    .where('competencyId','==',row.competencyId)
    .where('cohortId','==',row.cohortId).limit(51);
  const page=await tx.get(query);
  if(page.size>50)throw Error('retention_assessment_scope_too_large');
  for(const doc of page.docs){
    const a=await Rubric.assessment(tx,Rubric.collections(root),doc.id,
      row.institutionId,row.courseId);
    if(a.performanceEvidence&&Object.values(a.performanceEvidence)
      .some(v=>v?.evidenceId===row.recordId))throw Error('retention_evidence_referenced_by_assessment');
  }
}
function reviewedLongEnough(row,now){
  const anchor=Date.parse(row.reviewedAtUtc||'');
  return row.status==='approved'&&Number.isFinite(anchor)&&
    now.getTime()-anchor>=MIN_APPROVED_MS;
}
async function run({db,input,auth,serverTimestamp,now=()=>new Date()}){
  if(!input||JSON.stringify(input).length>1800)throw Error('invalid_retention_request');
  const inst=L.identifier(input.institutionId,L.INST),course=G.id(input.courseId),
    skill=G.id(input.competencyId),cohort=G.id(input.cohortId),
    id=String(input.evidenceId||''),action=input.action;
  if(!['evidenceRetentionRequest','evidenceRetentionApprove','evidenceRetentionReject',
    'evidenceRetentionHold','evidenceRetentionReleaseHold'].includes(action)||
    !E.EVIDENCE.test(id)||L.member(auth,inst)!=='admin')throw Error('permission_denied');
  const root=db.collection('institutions').doc(inst),requestRef=root
    .collection('academy_competency_retention_requests').doc(requestId(id));
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,course);
    await P.permission(tx,root,anc,auth,'approve');
    const row=await R.verified(tx,root,id,inst,course,skill,cohort);
    L.revision(input.expectedRevision,row.revision);
    const stamp=()=>serverTimestamp(),nowAt=now();
    if(!Number.isFinite(nowAt.getTime()))throw Error('invalid_server_clock');
    if(['evidenceRetentionHold','evidenceRetentionReleaseHold'].includes(action)){
      if(!['approved','submitted'].includes(row.status))throw Error('retention_hold_status_invalid');
      const hold=action==='evidenceRetentionHold';
      if(Boolean(row.legalHold)===hold)throw Error('retention_hold_state_unchanged');
      const next={...row,legalHold:hold,legalHoldReason:hold?reason(input.reason):'',
        legalHoldBy:auth.uid,revision:row.revision+1};
      R.save(tx,root,row,next,stamp,auth.uid,action);
      return {status:next.status,legalHold:next.legalHold,revision:next.revision};
    }
    if(row.legalHold)throw Error('retention_legal_hold_active');
    if(!reviewedLongEnough(row,nowAt))throw Error('retention_approved_minimum_not_met');
    await assertUnreferenced(tx,root,row);
    const rs=await tx.get(requestRef),prior=rs.exists?rs.data():null;
    if(action==='evidenceRetentionRequest'){
      if(prior&&prior.status==='pending')throw Error('retention_request_already_pending');
      if(prior&&prior.status==='approved')throw Error('retention_request_already_approved');
      const explanation=reason(input.reason),revision=(prior?.revision||0)+1;
      const req={requestId:requestId(id),institutionId:inst,evidenceId:id,
        evidenceRevision:row.revision,requesterUid:auth.uid,
        status:'pending',reason:explanation,revision,requestedAtUtc:nowAt.toISOString()};
      tx.set(requestRef,req);
      tx.create(root.collection('academy_competency_retention_request_audit')
        .doc(`${requestId(id)}_r${revision}`),{digest:G.digest(req),revision,actorUid:auth.uid,at:stamp()});
      return {status:'pending',revision};
    }
    if(!prior||prior.status!=='pending'||prior.evidenceId!==id||
      prior.institutionId!==inst||prior.evidenceRevision!==row.revision||
      prior.requesterUid===auth.uid)throw Error('retention_independent_review_required');
    const a=await tx.get(root.collection('academy_competency_retention_request_audit')
      .doc(`${requestId(id)}_r${prior.revision}`));
    if(!a.exists||a.data()?.digest!==G.digest(prior))throw Error('retention_request_integrity_failed');
    const approve=action==='evidenceRetentionApprove';
    const nextReq={...prior,status:approve?'approved':'rejected',revision:prior.revision+1,
      reviewerUid:auth.uid,decisionReason:reason(input.reason),decidedAtUtc:nowAt.toISOString()};
    tx.set(requestRef,nextReq);
    tx.create(root.collection('academy_competency_retention_request_audit')
      .doc(`${requestId(id)}_r${nextReq.revision}`),{
        digest:G.digest(nextReq),revision:nextReq.revision,actorUid:auth.uid,at:stamp()});
    if(approve){
      const next={...row,status:'delete_pending',revision:row.revision+1,
        cancelRequestedAtUtc:nowAt.toISOString(),cancelRequestedBy:auth.uid,
        retentionRequestId:requestId(id)};
      R.save(tx,root,row,next,stamp,auth.uid,'approved_evidence_retention_authorized');
      return {status:'delete_pending',revision:next.revision,deletionAfterMinutes:15};
    }
    return {status:'rejected',revision:row.revision};
  });
}
module.exports={run,reason,requestId,reviewedLongEnough,assertUnreferenced,MIN_APPROVED_MS};
