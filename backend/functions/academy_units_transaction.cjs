'use strict';
const {txAll}=require('./tx_all.cjs');
const U=require('./academy_units_logic.cjs');
const Batch=require('./academy_completion_batch_logic.cjs');
const {publishedParent}=require('./academy_workflow_transaction.cjs');
const {auditEvent}=require('./academy_workflow_logic.cjs');
function context(db,inst){
  const root=db.collection('institutions').doc(U.identifier(inst,U.INST));
  return {root,catalog:root.collection('academy_catalog'),
    requests:root.collection('academy_unit_change_requests'),
    audits:root.collection('academy_unit_change_audit')};
}
async function proposeUnitPlan({db,input,auth,serverTimestamp}){
  U.identifier(input?.courseId);
  const ctx=context(db,input?.institutionId);
  return db.runTransaction(async tx=>{
    const courseRef=ctx.catalog.doc(input.courseId);
    const snap=await tx.get(courseRef);
    const course=U.checkCourse(snap.exists?snap.data():null,input.institutionId,input.courseId);
    const plan=U.prepareProposal({input,auth,course});
    // The whole plan is an immutable request until an independent reviewer accepts it.
    const ref=ctx.requests.doc();
    const request={...plan,recordId:ref.id,createdAt:serverTimestamp(),updatedAt:serverTimestamp()};
    tx.create(ref,request);
    tx.create(ctx.audits.doc(),{action:'propose',requestId:ref.id,courseId:input.courseId,
      actorUid:auth.uid,institutionId:input.institutionId,
      digest:U.digest(request.proposedOutline),at:serverTimestamp()});
    return {requestId:ref.id,status:'submitted',revision:1};
  });
}
async function decideUnitPlan({db,input,auth,serverTimestamp}){
  U.identifier(input?.requestId);
  U.identifier(input?.courseId);
  const ctx=context(db,input?.institutionId);
  return db.runTransaction(async tx=>{
    const ref=ctx.requests.doc(input.requestId),courseRef=ctx.catalog.doc(input.courseId);
    const [snap,courseSnap]=await txAll([tx.get(ref),tx.get(courseRef)]);
    if(!snap.exists)throw new Error('unit_request_not_found');
    const request=snap.data();
    const {actor,action,decisionReason}=U.checkDecision({input,auth,request});
    let course=null,epoch=null,plan=null,removed=[],obsoletePolicies=[];
    if(action==='approve'){
      course=U.checkCourse(courseSnap.exists?courseSnap.data():null,
        input.institutionId,input.courseId);
      if(course.revision!==request.baseCourseRevision||
        U.digest(course.outline)!==request.baseOutlineDigest)
        throw new Error('unit_course_changed');
      plan=U.normalizedOutline(course,request.proposedOutline);
      // A reordering cannot silently change the meaning of an approved prerequisite.
      for(let n=0;n<plan.outline.length;n++){
        const unit=plan.outline[n],gate=course.unitAccess?.[unit.id];
        if(gate?.requiresPrevious&&(n===0||gate.previousUnitId!==plan.outline[n-1].id))
          throw Error('unit_plan_breaks_prerequisites');
      }
      if(plan.plannedSeconds!==request.proposedSeconds)throw new Error('unit_request_integrity_failed');
      const newIds=new Set(plan.outline.map(u=>u.id));
      removed=course.outline.map(u=>u.id).filter(id=>!newIds.has(id));
      if(removed.length!==request.removedUnitIds.length||
        removed.some((id,index)=>request.removedUnitIds[index]!==id))
        throw new Error('unit_request_integrity_failed');
      // Reads of all attached lesson records must precede every write.
      const linked=await tx.get(ctx.catalog.where('parentId','==',input.courseId).limit(301));
      if(linked.size>300)throw new Error('unit_lesson_index_limit');
      if(linked.docs.some(doc=>{
        const row=doc.data();
        return row.type==='lesson'&&row.institutionId===input.institutionId&&
          removed.includes(row.unitId);
      }))throw new Error('unit_has_linked_lessons');
      const access=require('./academy_unit_availability_logic.cjs');
      for(const unitId of removed){
        const ref=ctx.root.collection('academy_unit_access_policies').doc(
          access.key(input.courseId,unitId));
        const old=await tx.get(ref);
        if(old.exists){
          access.checkPolicy(old.data(),input.courseId,unitId,input.institutionId);
          obsoletePolicies.push(ref);
        }
      }
      await publishedParent(tx,ctx.root,course);
      epoch=await Batch.getEpoch(tx,ctx.root,input.courseId);
    }
    const status=action==='approve'?'approved':action==='reject'?'rejected':'cancelled';
    tx.update(ref,{status,revision:2,reviewerUid:actor,
      decisionReason,updatedAt:serverTimestamp()});
    if(course){
      const access=Object.fromEntries(Object.entries(course.unitAccess||{})
        .filter(([id])=>!removed.includes(id)));
      const outlinePrivacy=Object.values(access).some(g=>g.hideTitle)?'restricted':'public';
      const next={...course,outline:plan.outline,plannedSeconds:plan.plannedSeconds,
        unitAccess:access,outlinePrivacy,revision:course.revision+1,lastEditorUid:request.requestedByUid,
        lastReviewerUid:actor};
      tx.update(courseRef,{outline:plan.outline,plannedSeconds:plan.plannedSeconds,
        unitAccess:access,outlinePrivacy,revision:next.revision,lastEditorUid:request.requestedByUid,
        lastReviewerUid:actor,updatedAt:serverTimestamp()});
      tx.create(ctx.root.collection('academy_audit').doc(),
        {...auditEvent('unit_outline_approve',actor,course,next),at:serverTimestamp()});
      Batch.writeEpoch(tx,ctx.root,input.courseId,null,epoch);
      // A removed, unlinked unit must not leave a hidden/scheduled policy that
      // silently affects a newly created unit with the same identifier.
      for(const ref of obsoletePolicies)tx.delete(ref);
    }
    tx.create(ctx.audits.doc(),{action,requestId:input.requestId,
      courseId:input.courseId,actorUid:actor,institutionId:input.institutionId,
      digest:request.proposedOutlineDigest,at:serverTimestamp()});
    return {status,revision:2,courseRevision:course?course.revision+1:null};
  });
}
module.exports={context,proposeUnitPlan,decideUnitPlan};
