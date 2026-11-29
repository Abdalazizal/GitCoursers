'use strict';
const L=require('./academy_lesson_access_logic.cjs');
const U=require('./academy_units_logic.cjs');
const S=require('./academy_lesson_studio_logic.cjs');
const Studio=require('./academy_lesson_studio_transaction.cjs');
const Batch=require('./academy_completion_batch_logic.cjs');
async function run({db,input,auth,serverTimestamp=()=>null}){
  const {inst,courseId}=S.actor(input,auth),lessonId=input.lessonId?
    U.identifier(input.lessonId):null;
  const op=input.action;
  if(!['gatePropose','gateDecide','gateList'].includes(op))
    throw Error('invalid_lesson_gate_action');
  const ctx=Studio.ctx(db,inst),requests=ctx.root.collection('academy_lesson_gate_requests'),
    audit=ctx.root.collection('academy_lesson_gate_audit');
  return db.runTransaction(async tx=>{
    const anc=await Studio.authorization(tx,ctx,auth,courseId,op!=='gateList');
    if(op==='gatePropose'){
      if(!lessonId)throw Error('invalid_identifier');
      const doc=await tx.get(ctx.catalog.doc(lessonId));
      const row=S.check(doc.exists?doc.data():null,lessonId,inst,courseId,anc.course);
      if(input.expectedCourseRevision!==anc.course.revision||
        input.expectedLessonRevision!==row.revision||
        input.expectedGateRevision!==(row.lessonVisibilityRevision||0))
        throw Error('revision_conflict');
      const next=L.profile(input),old=L.current(row);
      if(JSON.stringify(next)===JSON.stringify(old))throw Error('lesson_gate_no_changes');
      if(row.status!=='published')throw Error('lesson_gate_requires_published_lesson');
      const reason=input.reason?.trim();
      if(typeof reason!=='string'||reason.length<8||reason.length>400)
        throw Error('lesson_gate_reason_required');
      const ref=requests.doc(),planned={recordId:ref.id,institutionId:inst,courseId,
        lessonId,requestedByUid:auth.uid,status:'submitted',revision:1,
        baseLessonRevision:row.revision,baseCourseRevision:anc.course.revision,
        baseGateRevision:row.lessonVisibilityRevision||0,reason,...next};
      planned.digest=L.digest(planned);
      tx.create(ref,{...planned,createdAt:serverTimestamp()});
      tx.create(audit.doc(),{action:'propose',institutionId:inst,
        courseId,lessonId,requestId:ref.id,actorUid:auth.uid,digest:planned.digest,
        at:serverTimestamp()});
      return {requestId:ref.id,status:'submitted',revision:1};
    }
    if(op==='gateList'){
      if(!lessonId)throw Error('invalid_identifier');
      const snap=await tx.get(ctx.catalog.doc(lessonId));
      const row=S.check(snap.exists?snap.data():null,lessonId,inst,courseId,anc.course);
      const reqs=await tx.get(requests.where('lessonId','==',lessonId).limit(31));
      if(reqs.size>30)throw Error('lesson_gate_review_list_limit');
      return {mode:L.current(row),gateRevision:row.lessonVisibilityRevision||0,
        lessonRevision:row.revision,courseRevision:anc.course.revision,
        requests:reqs.docs.map(d=>L.checkRequest(d.data(),d.id,inst,courseId))
          .filter(r=>auth.token.role==='admin'||r.requestedByUid===auth.uid)
          .map(r=>({requestId:r.recordId,mode:r.mode,startOn:r.startOn,
            endOn:r.endOn,requestedByUid:r.requestedByUid,reason:r.reason,
            status:r.status,revision:r.revision})),
        scope:'staff_reviewed_lesson_visibility_not_unit_permission'};
    }
    const requestId=U.identifier(input.requestId),ref=requests.doc(requestId),snap=await tx.get(ref);
    const request=L.checkRequest(snap.exists?snap.data():null,requestId,inst,courseId);
    if(request.status!=='submitted'||input.expectedRevision!==request.revision)
      throw Error('revision_conflict');
    if(!['approve','reject','cancel'].includes(input.decision))
      throw Error('invalid_lesson_gate_decision');
    if(input.decision==='cancel'){
      if(auth.uid!==request.requestedByUid)throw Error('permission_denied');
    }else{
      if(auth.token.role!=='admin')throw Error('permission_denied');
      if(auth.uid===request.requestedByUid)throw Error('separation_of_duties');
      if(input.decision==='reject'&&(typeof input.decisionReason!=='string'||
        input.decisionReason.trim().length<8||input.decisionReason.length>400))
        throw Error('lesson_gate_rejection_reason_required');
    }
    let changed=null,epoch=null;
    if(input.decision==='approve'){
      const doc=await tx.get(ctx.catalog.doc(request.lessonId));
      const row=S.check(doc.exists?doc.data():null,request.lessonId,inst,courseId,anc.course);
      if(row.status!=='published'||row.revision!==request.baseLessonRevision||
        anc.course.revision!==request.baseCourseRevision||
        (row.lessonVisibilityRevision||0)!==request.baseGateRevision)
        throw Error('lesson_gate_stale');
      epoch=await Batch.getEpoch(tx,ctx.root,courseId);
      changed={ref:ctx.catalog.doc(request.lessonId),revision:(row.lessonVisibilityRevision||0)+1,
        gate:L.snapshot(request)};
    }
    const status=input.decision==='approve'?'approved':input.decision==='reject'?'rejected':'cancelled';
    tx.update(ref,{status,revision:2,reviewerUid:auth.uid,
      decisionReason:input.decision==='reject'?input.decisionReason.trim():'',
      updatedAt:serverTimestamp()});
    if(changed){tx.update(changed.ref,{lessonVisibility:changed.gate,
      lessonVisibilityRevision:changed.revision,
      lessonVisibilityRequestId:requestId,updatedAt:serverTimestamp()});
      Batch.writeEpoch(tx,ctx.root,courseId,null,epoch);}
    tx.create(audit.doc(),{action:input.decision,institutionId:inst,courseId,
      lessonId:request.lessonId,requestId,actorUid:auth.uid,
      digest:request.digest,at:serverTimestamp()});
    return {status,revision:2,gateRevision:changed?.revision||null,
      propagation:'lesson_document_atomic_epoch_invalidated'};
  });
}
module.exports={run};
