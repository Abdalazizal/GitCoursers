'use strict';
const P=require('./academy_learning_hall_policy_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Studio=require('./academy_lesson_studio_transaction.cjs');
const Prereq=require('./academy_prerequisite_access.cjs');

async function validateScope(tx,root,inst,courseId,lessonId){
  const col=root.collection('academy_catalog');
  const courseSnap=await tx.get(col.doc(courseId));
  const course=courseSnap.exists?courseSnap.data():null;
  if(!course||course.recordId!==courseId||course.institutionId!==inst||
    course.type!=='course'||course.status!=='published'||
    !Number.isSafeInteger(course.revision))throw Error('learning_hall_course_not_published');
  let lesson=null;
  if(lessonId){const snap=await tx.get(col.doc(lessonId));lesson=snap.exists?snap.data():null;
    if(!lesson||lesson.recordId!==lessonId||lesson.institutionId!==inst||
      lesson.parentId!==courseId||lesson.type!=='lesson'||lesson.status!=='published'||
      !Number.isSafeInteger(lesson.revision))throw Error('learning_hall_lesson_not_published');}
  return {course,lesson};
}
async function policyRead(tx,root,inst,courseId,lessonId=''){
  const col=root.collection('academy_learning_hall_policies');
  const audit=root.collection('academy_learning_hall_policy_audit');
  const key=P.id(courseId,lessonId);const snap=await tx.get(col.doc(key));
  const policy=P.verifyPolicy(snap.exists?snap.data():null,key,inst,courseId,lessonId);
  if(policy){const receipt=await tx.get(audit.doc(`${key}_r${policy.revision}`));
    if(!receipt.exists||receipt.data().digest!==policy.digest||
      receipt.data().requestId!==policy.requestId||receipt.data().revision!==policy.revision)
      throw Error('learning_hall_policy_audit_integrity_failed');}
  return policy;
}
async function getEffective(tx,root,inst,courseId,lessonId=''){
  const base=await policyRead(tx,root,inst,courseId,'');
  const override=lessonId?await policyRead(tx,root,inst,courseId,lessonId):null;
  return P.effective(base,override);
}
async function staff(tx,ctx,auth,courseId){
  // Real course ancestry and department role checks, not only a token role.
  return Studio.authorization(tx,{root:ctx.root,catalog:ctx.root.collection('academy_catalog'),
    audit:ctx.root.collection('academy_audit')},auth,courseId,false);
}
async function runLearningHallPolicy({db,auth,input,now=()=>new Date(),
  authorizeStaff=staff,authorizeLearner=null}){
  const r=P.request(input),role=L.member(auth,r.institutionId,['student','teacher','admin']);
  const root=db.collection('institutions').doc(r.institutionId);
  const policies=root.collection('academy_learning_hall_policies');
  const requests=root.collection('academy_learning_hall_policy_requests');
  const audit=root.collection('academy_learning_hall_policy_audit');
  const scopeId=P.id(r.courseId,r.lessonId);
  const clock=()=>{const value=now();if(!(value instanceof Date)||!Number.isFinite(value.getTime()))
    throw Error('invalid_server_clock');return value.toISOString();};
  return db.runTransaction(async tx=>{
    if(role==='student'){
      if(r.action!=='get'||!r.lessonId)throw Error('permission_denied');
      if(!r.cohortId)throw Error('learning_hall_cohort_required');
      // Recheck enrollment, publication, unit gates and prerequisites on every read.
      if(authorizeLearner)await authorizeLearner(tx,root,auth,r);
      else{
        const ctx=T.context(db,r.institutionId);
        const anc=await T.ancestry(tx,root,r.institutionId,r.lessonId);
        if(anc.course.recordId!==r.courseId)throw Error('learning_hall_course_mismatch');
        if(!r.cohortId)throw Error('learning_hall_cohort_required');
        const {proof}=await T.learner(tx,ctx,auth,anc,r.cohortId);
        const verified=await Prereq.evaluateTarget(tx,root,anc.course,'lesson',
          r.lessonId,auth.uid,r.cohortId,proof);
        if(!verified.allowed)throw Error('prerequisite_not_completed');
      }
    }else await authorizeStaff(tx,{root},auth,r.courseId);
    const {course,lesson}=await validateScope(tx,root,r.institutionId,r.courseId,r.lessonId);
    if(r.action==='get')return getEffective(tx,root,r.institutionId,r.courseId,r.lessonId);
    if(role==='student')throw Error('permission_denied');
    const prev=await policyRead(tx,root,r.institutionId,r.courseId,r.lessonId);
    if(r.action==='pending'){
      const page=await tx.get(requests.where('scopeId','==',scopeId)
        .where('status','==','submitted').limit(30));
      return {revision:prev?.revision||0,settings:prev?.settings||P.DEFAULT,
        requests:page.docs.map(d=>({id:d.id,...d.data()})).filter(q=>
          role==='admin'||q.proposerUid===auth.uid).map(q=>({
            requestId:q.id,status:q.status,revision:q.revision,proposerUid:q.proposerUid,
            reason:q.reason,settings:q.settings,decisionReason:q.decisionReason||''}))};
    }
    if(r.action==='propose'){
      if((prev?.revision||0)!==r.expectedRevision)throw Error('revision_conflict');
      const settings=P.profile(r.settings);
      if(P.digest(settings)===P.digest(prev?.settings||P.DEFAULT))throw Error('learning_hall_policy_no_changes');
      const ref=requests.doc();
      const entry={requestId:ref.id,institutionId:r.institutionId,courseId:r.courseId,
        lessonId:r.lessonId,scopeId,revision:1,status:'submitted',
        proposerUid:auth.uid,reason:r.reason.trim(),settings,
        baseRevision:prev?.revision||0,baseCourseRevision:course.revision,
        baseLessonRevision:lesson?.revision||0,createdAt:clock()};
      entry.digest=P.digest({institutionId:entry.institutionId,courseId:entry.courseId,
        lessonId:entry.lessonId,scopeId:entry.scopeId,proposerUid:entry.proposerUid,
        reason:entry.reason,settings:entry.settings,baseRevision:entry.baseRevision,
        baseCourseRevision:entry.baseCourseRevision,baseLessonRevision:entry.baseLessonRevision});
      tx.create(ref,entry);
      return {requestId:ref.id,status:'submitted',revision:1};
    }
    const ref=requests.doc(r.requestId),snap=await tx.get(ref),request=snap.exists?snap.data():null;
    if(!request||request.requestId!==r.requestId||request.institutionId!==r.institutionId||
      request.courseId!==r.courseId||request.lessonId!==r.lessonId||request.scopeId!==scopeId||
      request.status!=='submitted'||request.revision!==r.expectedRevision)
      throw Error('revision_conflict');
    const expectedDigest=P.digest({institutionId:request.institutionId,
      courseId:request.courseId,lessonId:request.lessonId,scopeId:request.scopeId,
      proposerUid:request.proposerUid,reason:request.reason,settings:request.settings,
      baseRevision:request.baseRevision,baseCourseRevision:request.baseCourseRevision,
      baseLessonRevision:request.baseLessonRevision});
    if(request.digest!==expectedDigest)throw Error('learning_hall_policy_request_integrity_failed');
    if(r.decision==='cancel'){
      if(request.proposerUid!==auth.uid)throw Error('permission_denied');
    }else{
      if(role!=='admin')throw Error('permission_denied');
      if(request.proposerUid===auth.uid)throw Error('separation_of_duties');
    }
    const stamp=clock();
    if(r.decision==='approve'){
      if(request.baseRevision!==(prev?.revision||0)||
        request.baseCourseRevision!==course.revision||
        request.baseLessonRevision!==(lesson?.revision||0))throw Error('learning_hall_policy_stale');
      const settings=P.profile(request.settings),revision=(prev?.revision||0)+1;
      const record={id:scopeId,institutionId:r.institutionId,courseId:r.courseId,
        lessonId:r.lessonId,revision,schemaVersion:1,status:'approved',
        reviewerUid:auth.uid,requestId:r.requestId,settings,digest:P.digest(settings),
        updatedAt:stamp};
      if(prev)tx.set(policies.doc(scopeId),record);else tx.create(policies.doc(scopeId),record);
      tx.create(audit.doc(`${scopeId}_r${revision}`),{
        scopeId,revision,requestId:r.requestId,digest:record.digest,
        action:'approve',actorUid:auth.uid,at:stamp});
    }
    tx.update(ref,{status:r.decision==='approve'?'approved':r.decision==='reject'?'rejected':'cancelled',
      revision:request.revision+1,reviewerUid:auth.uid,
      decisionReason:r.decision==='reject'?r.decisionReason.trim():'',decidedAt:stamp});
    return {status:r.decision==='approve'?'approved':r.decision==='reject'?'rejected':'cancelled',
      revision:request.revision+1,policyRevision:r.decision==='approve'?(prev?.revision||0)+1:(prev?.revision||0)};
  });
}
module.exports={runLearningHallPolicy,getEffective,policyRead,validateScope};
