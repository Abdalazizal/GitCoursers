'use strict';
const G=require('./academy_unit_availability_logic.cjs');
const U=require('./academy_units_logic.cjs');
const Batch=require('./academy_completion_batch_logic.cjs');
const {assertActor}=require('./academy_workflow_logic.cjs');
const Department=require('./academy_department_enterprise_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const LessonGate=require('./academy_lesson_access_logic.cjs');
function context(db,inst){
  const root=db.collection('institutions').doc(G.identifier(inst,G.INST));
  return {root,catalog:root.collection('academy_catalog'),
    policies:root.collection('academy_unit_access_policies'),
    requests:root.collection('academy_unit_access_requests'),
    audits:root.collection('academy_unit_access_audit')};
}
function checkCourse(row,inst,id){
  return U.checkCourse(row,inst,id);
}
async function staff(tx,ctx,auth,course,action){
  const role=auth?.token?.role;
  assertActor(auth,ctx.root.id,action==='approve'?'review':'edit');
  if(role==='teacher'){
    if(action==='approve'||course.lastEditorUid!==auth.uid)
      throw Error('permission_denied');
  }else{
    // Require a live department grant; a role claim alone is not enough.
    const anc=await Course.courseAncestry(tx,ctx.root,ctx.root.id,course.recordId);
    const ref=ctx.root.collection('academy_department_access').doc(
      Department.accessKey(anc.department.recordId,auth.uid));
    const snap=await tx.get(ref);
    D.assertAccess(auth,snap.exists?snap.data():null,anc.department.recordId,
      action==='approve'?'approve':'view');
  }
}
async function propose({db,input,auth,serverTimestamp}){
  const ctx=context(db,input?.institutionId);
  G.identifier(input?.courseId);G.identifier(input?.unitId);
  return db.runTransaction(async tx=>{
    const c=await tx.get(ctx.catalog.doc(input.courseId));
    const course=checkCourse(c.exists?c.data():null,ctx.root.id,input.courseId);
    await staff(tx,ctx,auth,course,'propose');
    const ps=await tx.get(ctx.policies.doc(G.key(input.courseId,input.unitId)));
    const prepared=G.proposal(input,auth.uid,course,ps.exists?ps.data():null);
    const ref=ctx.requests.doc();
    tx.create(ref,{...prepared,recordId:ref.id,createdAt:serverTimestamp(),
      updatedAt:serverTimestamp()});
    tx.create(ctx.audits.doc(),{requestId:ref.id,action:'propose',actorUid:auth.uid,
      institutionId:ctx.root.id,courseId:input.courseId,unitId:input.unitId,
      digest:prepared.digest,at:serverTimestamp()});
    return {requestId:ref.id,status:'submitted',revision:1};
  });
}
async function decide({db,input,auth,serverTimestamp}){
  const ctx=context(db,input?.institutionId);
  G.identifier(input?.requestId);G.identifier(input?.courseId);
  if(!['approve','reject','cancel'].includes(input?.action))throw Error('invalid_unit_decision');
  if(input.action==='reject'&&(!input.decisionReason||
      input.decisionReason.trim().length<8||input.decisionReason.length>400))
    throw Error('unit_gate_rejection_reason_required');
  return db.runTransaction(async tx=>{
    const reqRef=ctx.requests.doc(input.requestId),rs=await tx.get(reqRef);
    if(!rs.exists)throw Error('unit_gate_request_not_found');
    const request=G.checkRequest(rs.data(),input.requestId,ctx.root.id);
    if(request.courseId!==input.courseId||request.status!=='submitted'||
      input.expectedRevision!==request.revision)throw Error('revision_conflict');
    const cs=await tx.get(ctx.catalog.doc(request.courseId));
    const course=checkCourse(cs.exists?cs.data():null,ctx.root.id,request.courseId);
    if(input.action==='cancel'){
      assertActor(auth,ctx.root.id,'edit');
      if(auth.uid!==request.requestedByUid)throw Error('permission_denied');
    }else{
      await staff(tx,ctx,auth,course,'approve');
      if(auth.uid===request.requestedByUid)throw Error('separation_of_duties');
    }
    const accessRef=ctx.policies.doc(G.key(request.courseId,request.unitId));
    let policy=null,epoch=null;
    if(input.action==='approve'){
      if(course.status!=='published'||course.revision!==request.baseCourseRevision||
        !course.outline.some(u=>u.id===request.unitId))throw Error('unit_gate_stale');
      const ps=await tx.get(accessRef);
      const previous=ps.exists?G.checkPolicy(ps.data(),request.courseId,request.unitId,ctx.root.id):null;
      if((previous?.revision||0)!==request.baseGateRevision)
        throw Error('unit_gate_stale');
      // Course-level policy is authoritative; one atomic update covers arbitrarily
      // many lessons without a 300-document fan-out or partial visibility.
      epoch=await Batch.getEpoch(tx,ctx.root,request.courseId);
      policy={key:accessRef.id,courseId:request.courseId,unitId:request.unitId,
        institutionId:ctx.root.id,mode:request.mode,startOn:request.startOn,endOn:request.endOn,
        requiresPrevious:!!request.requiresPrevious,previousUnitId:request.previousUnitId||'',
        hideTitle:!!request.hideTitle,
        revision:(previous?.revision||0)+1,lastReviewerUid:auth.uid,
        sourceRequestId:request.recordId};
    }
    const status=input.action==='approve'?'approved':input.action==='reject'?'rejected':'cancelled';
    tx.update(reqRef,{status,revision:2,reviewerUid:auth.uid,
      decisionReason:input.action==='reject'?input.decisionReason.trim():'',
      updatedAt:serverTimestamp()});
    if(policy){
      const gate=G.gateSnapshot(policy);
      if(policy.revision===1)tx.create(accessRef,{...policy,updatedAt:serverTimestamp()});
      else tx.set(accessRef,{...policy,updatedAt:serverTimestamp()});
      const access={...(course.unitAccess||{}),[request.unitId]:gate};
      if(Object.keys(access).length>100)throw Error('unit_access_map_limit');
      const outlinePrivacy=Object.values(access).some(x=>x.hideTitle)?'restricted':'public';
      tx.update(ctx.catalog.doc(request.courseId),{revision:course.revision+1,
        unitAccess:access,outlinePrivacy,updatedAt:serverTimestamp()});
      Batch.writeEpoch(tx,ctx.root,request.courseId,null,epoch);
    }
    tx.create(ctx.audits.doc(),{requestId:request.recordId,action:input.action,
      actorUid:auth.uid,institutionId:ctx.root.id,courseId:request.courseId,
      unitId:request.unitId,digest:request.digest,at:serverTimestamp()});
    return {status,revision:2,courseRevision:policy?course.revision+1:null,
      propagation:'course_policy_atomic',impactedLessonCount:null};
  });
}
async function list({db,input,auth}){
  const ctx=context(db,input?.institutionId),id=G.identifier(input?.courseId);
  return db.runTransaction(async tx=>{
    const cs=await tx.get(ctx.catalog.doc(id));
    const course=checkCourse(cs.exists?cs.data():null,ctx.root.id,id);
    await staff(tx,ctx,auth,course,'list');
    const policies=[];
    for(const unit of course.outline){
      const snap=await tx.get(ctx.policies.doc(G.key(id,unit.id)));
      const row=snap.exists?G.checkPolicy(snap.data(),id,unit.id,ctx.root.id):null;
      policies.push({unitId:unit.id,mode:row?.mode||'open',startOn:row?.startOn||'',
        endOn:row?.endOn||'',requiresPrevious:!!row?.requiresPrevious,
        hideTitle:!!row?.hideTitle,revision:row?.revision||0});
    }
    const reqs=await tx.get(ctx.requests.where('courseId','==',id).limit(31));
    if(reqs.size>30)throw Error('unit_gate_list_limit');
    const requests=reqs.docs.map(d=>G.checkRequest(d.data(),d.id,ctx.root.id))
      .filter(r=>auth.token.role==='admin'||r.requestedByUid===auth.uid)
      .map(r=>({requestId:r.recordId,unitId:r.unitId,mode:r.mode,startOn:r.startOn,
        endOn:r.endOn,requiresPrevious:!!r.requiresPrevious,hideTitle:!!r.hideTitle,
        status:r.status,revision:r.revision,reason:r.reason,
        requestedByUid:r.requestedByUid,decisionReason:r.decisionReason||''}));
    return {courseId:id,courseRevision:course.revision,policies,requests};
  });
}
/** Staff-only management above; list published lessons through a separate vetted
 * callable for students, because Firestore security rules are NOT query filters.
 */
async function studentDirectory({db,input,auth,now=()=>new Date()}){
  const ctx=context(db,input?.institutionId),courseId=G.identifier(input?.courseId);
  const L=require('./academy_training_assignments_logic.cjs');
  const T=require('./academy_training_assignments_transaction.cjs');
  const Prereq=require('./academy_unit_prerequisites.cjs');
  L.member(auth,ctx.root.id,['student']);
  const cohortId=G.identifier(input?.cohortId),cursor=input.cursor==null?null:G.identifier(input.cursor);
  const PAGE=20;
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,ctx.root,ctx.root.id,courseId);
    const enrolled=await T.learner(tx,{root:ctx.root},auth,anc,cohortId);
    let q=ctx.catalog.where('parentId','==',courseId).where('type','==','lesson')
      .where('status','==','published').orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const snap=await tx.get(q.limit(PAGE+1));
    const docs=snap.docs.slice(0,PAGE),rows=[],allowed=new Map();
    const ids=new Set(anc.course.outline.map(u=>u.id));
    for(const doc of docs){
      const row=doc.data();
      if(row.recordId!==doc.id||row.type!=='lesson'||row.institutionId!==ctx.root.id||
        row.parentId!==courseId||!ids.has(row.unitId))throw Error('unit_lesson_integrity_failed');
      if(!LessonGate.isAvailable(row,anc.course,now()))continue;
      if(!allowed.has(row.unitId)){
        allowed.set(row.unitId,await Prereq.unitIsUnlocked(tx,ctx.root,anc.course,
          row.unitId,auth.uid,cohortId,enrolled.proof));
      }
      if(!allowed.get(row.unitId))continue;
      rows.push({recordId:row.recordId,type:row.type,status:row.status,
        institutionId:row.institutionId,parentId:row.parentId,unitId:row.unitId,
        title:row.title,description:row.description,sequence:row.sequence,
        durationSeconds:row.durationSeconds,prerequisites:row.prerequisites,
        contentBlocks:row.contentBlocks});
    }
    return {items:rows,hasMore:snap.size>PAGE,
      nextCursor:snap.size>PAGE?docs.at(-1)?.id:null,
      scope:'admitted_enrolled_unlocked_published_lessons_only'};
  });
}
module.exports={context,propose,decide,list,studentDirectory};
