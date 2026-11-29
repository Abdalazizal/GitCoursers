'use strict';
const {txAll}=require('./tx_all.cjs');
const M=require('./academy_unit_lesson_moves_logic.cjs');
const U=require('./academy_units_logic.cjs');
const Batch=require('./academy_completion_batch_logic.cjs');
const Availability=require('./academy_unit_availability_logic.cjs');
const {publishedParent}=require('./academy_workflow_transaction.cjs');
const {auditEvent,assertActor}=require('./academy_workflow_logic.cjs');
const {createHash}=require('node:crypto');
function context(db,inst){
  const root=db.collection('institutions').doc(U.identifier(inst,U.INST));
  return {root,catalog:root.collection('academy_catalog'),
    moves:root.collection('academy_unit_lesson_moves'),
    audits:root.collection('academy_unit_lesson_move_audit')};
}
function uniqueKey(courseId,unitId,sequence){
  return createHash('sha256').update(`${courseId}|${unitId}|${sequence}`).digest('hex');
}
async function propose({db,input,auth,serverTimestamp}){
  const ctx=context(db,input?.institutionId);
  U.identifier(input?.courseId);U.identifier(input?.lessonId);
  return db.runTransaction(async tx=>{
    const [c,l]=await txAll([
      tx.get(ctx.catalog.doc(input.courseId)),tx.get(ctx.catalog.doc(input.lessonId))]);
    const plan=M.propose(input,auth,c.exists?c.data():null,l.exists?l.data():null);
    const ref=ctx.moves.doc();
    tx.create(ref,{...plan,recordId:ref.id,
      createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    tx.create(ctx.audits.doc(),{action:'propose',requestId:ref.id,
      courseId:plan.courseId,lessonId:plan.lessonId,institutionId:plan.institutionId,
      actorUid:auth.uid,digest:plan.digest,at:serverTimestamp()});
    return {requestId:ref.id,status:'submitted',revision:1};
  });
}
async function decide({db,input,auth,serverTimestamp}){
  const ctx=context(db,input?.institutionId);
  U.identifier(input?.courseId);U.identifier(input?.requestId);
  return db.runTransaction(async tx=>{
    const requestRef=ctx.moves.doc(input.requestId);
    const requestSnap=await tx.get(requestRef);
    if(!requestSnap.exists)throw Error('unit_move_not_found');
    const row=requestSnap.data();
    const {actor,action,decisionReason}=M.decide(input,auth,row);
    let lesson=null,after=null,epoch=null,oldKey=null,newKey=null;
    let oldRef=null,newRef=null,oldSnap=null,newSnap=null;
    if(action==='approve'){
      const [c,l]=await txAll([
        tx.get(ctx.catalog.doc(row.courseId)),tx.get(ctx.catalog.doc(row.lessonId))]);
      const course=U.checkCourse(c.exists?c.data():null,row.institutionId,row.courseId);
      lesson=M.checkLesson(l.exists?l.data():null,row.institutionId,row.courseId,row.lessonId);
      if(course.status!=='published'||course.revision!==row.baseCourseRevision||
        lesson.revision!==row.baseLessonRevision||lesson.unitId!==row.fromUnitId||
        lesson.sequence!==row.fromSequence)throw Error('unit_move_stale');
      if(!course.outline.some(u=>u.id===row.toUnitId)||
        !course.outline.some(u=>u.id===row.fromUnitId))throw Error('unit_not_found');
      if(lesson.prerequisites.length)throw Error('unit_move_has_prerequisites');
      if(auth.token.role==='teacher'||actor===lesson.lastEditorUid) { // Admin only review, never self-approve.
        if(actor===row.requestedByUid)throw Error('separation_of_duties');
      }
      const siblings=await tx.get(ctx.catalog.where('parentId','==',row.courseId).limit(301));
      if(siblings.size>300)throw Error('unit_lesson_index_limit');
      M.checkSiblings(siblings.docs,row);
      await publishedParent(tx,ctx.root,lesson);
      // The two immutable sequence index keys are changed atomically with the lesson.
      oldKey=uniqueKey(row.courseId,row.fromUnitId,row.fromSequence);
      newKey=uniqueKey(row.courseId,row.toUnitId,row.toSequence);
      oldRef=ctx.root.collection('academy_lesson_unique_keys').doc(oldKey);
      newRef=ctx.root.collection('academy_lesson_unique_keys').doc(newKey);
      [oldSnap,newSnap]=await txAll([tx.get(oldRef),tx.get(newRef)]);
      if(newSnap.exists&&newSnap.data()?.recordId!==row.lessonId)
        throw Error('duplicate_lesson_sequence');
      if(oldSnap.exists&&oldSnap.data()?.recordId!==row.lessonId)
        throw Error('lesson_key_integrity_failed');
      epoch=await Batch.getEpoch(tx,ctx.root,row.courseId);
      const ps=await tx.get(ctx.root.collection('academy_unit_access_policies').doc(
        Availability.key(row.courseId,row.toUnitId)));
      const policy=ps.exists?Availability.checkPolicy(ps.data(),row.courseId,
        row.toUnitId,row.institutionId):null;
      const nextGate=Availability.gateSnapshot(policy);
      after={...lesson,unitId:row.toUnitId,sequence:row.toSequence,unitGate:nextGate,
        revision:lesson.revision+1,lastEditorUid:row.requestedByUid,
        lastReviewerUid:actor};
    }
    const status=action==='approve'?'approved':action==='reject'?'rejected':'cancelled';
    tx.update(requestRef,{status,revision:2,decisionReason,reviewerUid:actor,
      updatedAt:serverTimestamp()});
    if(after){
      tx.update(ctx.catalog.doc(row.lessonId),{unitId:after.unitId,sequence:after.sequence,
        unitGate:after.unitGate,
        revision:after.revision,lastEditorUid:after.lastEditorUid,
        lastReviewerUid:actor,updatedAt:serverTimestamp()});
      if(oldSnap.exists&&oldKey!==newKey)tx.delete(oldRef);
      if(!newSnap.exists)tx.create(newRef,{recordId:row.lessonId,
        courseId:row.courseId,unitId:row.toUnitId,sequence:row.toSequence});
      tx.create(ctx.root.collection('academy_audit').doc(),
        {...auditEvent('unit_lesson_move',actor,lesson,after),at:serverTimestamp()});
      Batch.writeEpoch(tx,ctx.root,row.courseId,null,epoch);
    }
    tx.create(ctx.audits.doc(),{action,requestId:row.recordId,
      courseId:row.courseId,lessonId:row.lessonId,institutionId:row.institutionId,
      actorUid:actor,digest:row.digest,at:serverTimestamp()});
    return {status,revision:2,lessonRevision:after?.revision||null};
  });
}
async function list({db,input,auth}){
  const inst=U.identifier(input?.institutionId,U.INST),courseId=U.identifier(input?.courseId);
  if(auth?.token?.role==='admin')assertActor(auth,inst,'review');
  else assertActor(auth,inst,'edit');
  const ctx=context(db,inst);
  const page=await ctx.moves.where('courseId','==',courseId).limit(51).get();
  const visible=page.docs.map(d=>d.data()).filter(row=>
    row.institutionId===inst&&row.courseId===courseId&&
    (auth.token.role==='admin'||row.requestedByUid===auth.uid));
  return {items:visible.slice(0,50).map(row=>{
    M.checkRequest(row,row.recordId,inst,courseId);
    return {requestId:row.recordId,lessonId:row.lessonId,fromUnitId:row.fromUnitId,
      toUnitId:row.toUnitId,toSequence:row.toSequence,status:row.status,
      revision:row.revision,reason:row.reason,decisionReason:row.decisionReason||'',
      requestedByUid:row.requestedByUid};
  }),truncated:page.size>50};
}
module.exports={context,uniqueKey,propose,decide,list};
