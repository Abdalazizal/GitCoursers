'use strict';
const S=require('./academy_learning_hall_sessions_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Prereq=require('./academy_prerequisite_access.cjs');
const Policy=require('./academy_learning_hall_policy_transaction.cjs');
const Studio=require('./academy_lesson_studio_transaction.cjs');
async function authorize(tx,root,auth,r,role){
  const ancestor=await T.ancestry(tx,root,r.institutionId,r.lessonId);
  if(ancestor.course.recordId!==r.courseId)throw Error('live_session_course_mismatch');
  if(role==='student'){
    const ctx={root}, {proof}=await T.learner(tx,ctx,auth,ancestor,r.cohortId);
    const gate=await Prereq.evaluateTarget(tx,root,ancestor.course,'lesson',r.lessonId,
      auth.uid,r.cohortId,proof);
    if(!gate.allowed)throw Error('prerequisite_not_completed');
  }else await Studio.authorization(tx,{root,catalog:root.collection('academy_catalog'),
    audit:root.collection('academy_audit')},auth,r.courseId,false);
  const policy=await Policy.getEffective(tx,root,r.institutionId,r.courseId,r.lessonId);
  if(!policy.settings.allowLiveSessions)throw Error('live_sessions_disabled_by_policy');
}
async function runLearningHallSessions({db,auth,input,now=()=>new Date(),authorizeAccess=authorize}){
  const r=S.request(input),role=L.member(auth,r.institutionId,['student','teacher','admin']);
  const root=db.collection('institutions').doc(r.institutionId);
  const events=root.collection('academy_learning_hall_live_sessions');
  const audit=root.collection('academy_learning_hall_live_session_audit');
  const clock=()=>{const time=now();if(!(time instanceof Date)||!Number.isFinite(time.getTime()))
    throw Error('invalid_server_clock');return time;};
  return db.runTransaction(async tx=>{
    await authorizeAccess(tx,root,auth,r,role);
    const t=clock(),stamp=t.toISOString();
    if(r.action==='list'){
      // Both course and cohort are checked on every returned row. Limit is explicit.
      const snapshot=await tx.get(events.where('lessonId','==',r.lessonId).limit(100));
      const items=[];
      for(const doc of snapshot.docs){
        const entry=doc.data();
        if(entry.courseId!==r.courseId||entry.cohortId!==r.cohortId)continue;
        const row=S.verify(entry,doc.id,r);
        const receipt=await tx.get(audit.doc(`${doc.id}_r${row.revision}`));
        if(!receipt.exists||receipt.data().revision!==row.revision||
          receipt.data().digest!==S.digest(row))throw Error('live_session_audit_integrity_failed');
        // Student sees upcoming or recent sessions, but never an old private link.
        if(role==='student'&&(row.status!=='scheduled'||Date.parse(row.endsAt)<t.getTime()-3600000))continue;
        items.push(S.view(row,role,t.getTime()));
      }
      items.sort((a,b)=>a.startsAt.localeCompare(b.startsAt));
      return {items,scope:S.scope};
    }
    if(role==='student')throw Error('permission_denied');
    if(r.action==='schedule'){
      const data=S.session(r),start=Date.parse(data.startsAt);
      if(start<t.getTime()+5*60000||start>t.getTime()+365*86400000)
        throw Error('invalid_live_session_start_window');
      const ref=events.doc(),row={...data,id:ref.id,institutionId:r.institutionId,
        courseId:r.courseId,lessonId:r.lessonId,cohortId:r.cohortId,
        schemaVersion:1,scope:S.scope,revision:1,status:'scheduled',
        creatorUid:auth.uid,updatedAt:stamp};
      tx.create(ref,row);
      tx.create(audit.doc(`${ref.id}_r1`),{id:ref.id,revision:1,digest:S.digest(row),
        action:'schedule',actorUid:auth.uid,at:stamp});
      return {item:S.view(row,role,t.getTime()),scope:S.scope};
    }
    const ref=events.doc(r.sessionId),snap=await tx.get(ref);
    if(!snap.exists)throw Error('live_session_missing');
    const prior=S.verify(snap.data(),r.sessionId,r);
    const receipt=await tx.get(audit.doc(`${r.sessionId}_r${prior.revision}`));
    if(!receipt.exists||receipt.data().revision!==prior.revision||
      receipt.data().digest!==S.digest(prior))throw Error('live_session_audit_integrity_failed');
    if(prior.revision!==r.expectedRevision)throw Error('revision_conflict');
    if(prior.status!=='scheduled'||Date.parse(prior.endsAt)<t.getTime())
      throw Error('live_session_closed');
    const next={...prior,revision:prior.revision+1,updatedAt:stamp};
    if(r.action==='update'){
      const fields=S.session(r),start=Date.parse(fields.startsAt);
      if(start<t.getTime()+5*60000||start>t.getTime()+365*86400000)
        throw Error('invalid_live_session_start_window');
      Object.assign(next,fields);
    }else if(r.action==='cancel'){
      next.status='cancelled';next.cancellationReason=r.reason.trim();
      // Remove joining capability for cancelled session; stale links may still
      // work at external provider, so user must ALSO revoke provider meeting.
    }
    tx.set(ref,next);
    tx.create(audit.doc(`${r.sessionId}_r${next.revision}`),{
      id:r.sessionId,revision:next.revision,digest:S.digest(next),
      action:r.action,actorUid:auth.uid,at:stamp});
    return {item:S.view(next,role,t.getTime()),scope:S.scope};
  });
}
module.exports={authorize,runLearningHallSessions};
