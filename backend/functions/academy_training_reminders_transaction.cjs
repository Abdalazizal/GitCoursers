'use strict';
/** Subscription mutations and scheduled delivery stay on trusted server. */
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const N=require('./academy_learning_inbox_logic.cjs');
const R=require('./academy_training_reminders_logic.cjs');
function refs(root){return {records:root.collection('academy_training_reminder_subscriptions'),
  audit:root.collection('academy_training_reminder_audit')};}
async function read(tx,root,id,uid){
  const {records,audit}=refs(root),snap=await tx.get(records.doc(id));
  if(!snap.exists)return null;
  const row=R.validate(snap.data(),id,root.id,uid);
  const receipt=await tx.get(audit.doc(`${id}_r${row.revision}`));
  if(!receipt.exists||receipt.data().recordId!==id||
    receipt.data().revision!==row.revision||receipt.data().digest!==L.digest(row))
    throw new Error('training_reminder_audit_failed');
  return row;
}
function save(tx,root,before,after,action,actorUid,serverTimestamp){
  const {records,audit}=refs(root),id=after.subscriptionId;
  const document={...after,updatedAt:serverTimestamp()};
  if(before)tx.set(records.doc(id),document);
  else tx.create(records.doc(id),{...document,createdAt:serverTimestamp()});
  tx.create(audit.doc(`${id}_r${after.revision}`),{
    recordId:id,revision:after.revision,digest:L.digest(after),
    action,actorUid,at:serverTimestamp(),schemaVersion:1});
}
async function runTrainingReminder({db,input,auth,now=()=>new Date(),serverTimestamp=()=>null}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>650)throw new Error('invalid_training_reminder_request');
  const inst=L.identifier(input.institutionId,L.INST),uid=L.identifier(auth?.uid,L.UID);
  if(L.member(auth,inst,['student'])!=='student')throw new Error('permission_denied');
  if(!['status','subscribe','unsubscribe'].includes(input.action))
    throw new Error('invalid_training_reminder_action');
  const assignmentId=L.identifier(input.assignmentId,L.HW);
  const cohortId=L.identifier(input.cohortId);
  const id=R.subscriptionId(inst,assignmentId,cohortId,uid);
  const root=db.collection('institutions').doc(inst),ctx=T.context(db,inst);
  const day=R.dayUTC(now);
  return db.runTransaction(async tx=>{
    const previous=await read(tx,root,id,uid);
    if(input.action==='status')return {scope:R.SCOPE,item:R.visible(previous)};
    L.revision(input.expectedRevision,previous?.revision||0);
    if(input.action==='unsubscribe'){
      if(!previous)throw new Error('training_reminder_not_found');
      if(previous.status==='cancelled')throw new Error('training_reminder_already_cancelled');
      const next={...previous,status:'cancelled',revision:previous.revision+1};
      save(tx,root,previous,next,'unsubscribe',uid,serverTimestamp);
      return {scope:R.SCOPE,item:R.visible(next)};
    }
    // Revalidate the actual published assignment, independent programme admission,
    // membership and (if any) the student's reviewed/submitted evidence.
    const assignment=await T.assignmentRow(tx,ctx,assignmentId);
    if(assignment.status!=='published'||!assignment.dueOn||day>=assignment.dueOn)
      throw new Error('training_reminder_not_eligible');
    const anc=await T.ancestry(tx,root,inst,assignment.lessonId);
    const {proof}=await T.learner(tx,ctx,auth,anc,cohortId);
    const submission=(await T.submissionRow(tx,ctx,assignmentId,uid)).row;
    if(submission&&submission.status!=='returned')throw new Error('training_reminder_not_eligible');
    if(submission&&submission.attempts>=assignment.maxAttempts)
      throw new Error('training_reminder_not_eligible');
    if(previous?.status==='delivered'&&previous.assignmentRevision===assignment.revision)
      throw new Error('training_reminder_already_delivered');
    if(previous?.status==='armed'&&previous.assignmentRevision===assignment.revision&&
       previous.enrollmentRecordId===proof.enrollmentRecordId)
      throw new Error('training_reminder_already_subscribed');
    const next={subscriptionId:id,institutionId:inst,studentUid:uid,
      assignmentId,assignmentRevision:assignment.revision,lessonId:assignment.lessonId,
      courseId:anc.course.recordId,cohortId,
      enrollmentRecordId:proof.enrollmentRecordId,dueOn:assignment.dueOn,
      remindOn:R.remindOn(assignment.dueOn),status:'armed',revision:(previous?.revision||0)+1};
    save(tx,root,previous,next,'subscribe',uid,serverTimestamp);
    return {scope:R.SCOPE,item:R.visible(next)};
  });
}
// Used only by scheduled Cloud Function; caller must provide a live Firebase Auth
// user from Admin Auth, NEVER a caller-supplied student's claims.
async function processDueReminder({db,ref,user,now=()=>new Date(),serverTimestamp=()=>null}){
  const root=ref?.parent?.parent;
  if(!root||ref.parent.id!=='academy_training_reminder_subscriptions'||
    root.parent?.id!=='institutions')throw new Error('invalid_reminder_location');
  const inst=L.identifier(root.id,L.INST),day=R.dayUTC(now);
  const ctx=T.context(db,inst);
  return db.runTransaction(async tx=>{
    const raw=await tx.get(ref);
    if(!raw.exists)return 'missing';
    const studentUid=L.identifier(raw.data().studentUid,L.UID);
    const previous=await read(tx,root,ref.id,studentUid);
    if(previous.status!=='armed'||previous.remindOn>day)return 'not_due';
    let skip=false;
    if(!user||user.uid!==studentUid||user.disabled||!user.emailVerified||
      user.customClaims?.institutionId!==inst||user.customClaims?.role!=='student')skip=true;
    if(day>previous.dueOn)skip=true;
    if(!skip){
      try {
        const assignment=await T.assignmentRow(tx,ctx,previous.assignmentId);
        if(assignment.status!=='published'||assignment.revision!==previous.assignmentRevision||
          assignment.dueOn!==previous.dueOn||assignment.lessonId!==previous.lessonId)
          skip=true;
        if(!skip){
          const anc=await T.ancestry(tx,root,inst,assignment.lessonId);
          if(anc.course.recordId!==previous.courseId)throw new Error('training_reminder_binding_failed');
          const auth={uid:studentUid,token:{institutionId:inst,role:'student',email_verified:true}};
          const {proof}=await T.learner(tx,ctx,auth,anc,previous.cohortId);
          if(proof.enrollmentRecordId!==previous.enrollmentRecordId)skip=true;
          const submission=(await T.submissionRow(tx,ctx,assignment.assignmentId,studentUid)).row;
          if(submission&&(submission.status!=='returned'||submission.attempts>=assignment.maxAttempts))
            skip=true;
        }
      }catch(err){
        // Known eligibility failures may cancel the reminder. Broken audit data,
        // query failures and programmer errors MUST fail closed and get retried.
        if(['program_admission_required','active_course_enrollment_required',
          'training_ancestor_not_published','training_department_required',
          'training_lesson_unit_invalid','training_reminder_not_eligible',
          'unit_not_available','unit_prerequisite_not_completed','unit_prerequisite_batch_required']
          .includes(err.message))skip=true;
        else throw err;
      }
    }
    const next={...previous,status:skip?'skipped':'delivered',revision:previous.revision+1};
    save(tx,root,previous,next,skip?'skip':'deliver','system_scheduler',serverTimestamp);
    if(!skip)N.append(tx,root,{recordId:next.subscriptionId,revision:next.revision,
      courseId:next.courseId,lessonId:next.lessonId,cohortId:next.cohortId,
      assignmentId:next.assignmentId,dueOn:next.dueOn},'trainingDueSoon',
      studentUid,'system_scheduler',serverTimestamp,day);
    return skip?'skipped':'delivered';
  });
}
async function runDueReminders({db,fetchUser,now=()=>new Date(),serverTimestamp=()=>null,
  limit=R.PAGE_LIMIT}){
  if(!Number.isSafeInteger(limit)||limit<1||limit>R.PAGE_LIMIT)
    throw new Error('invalid_training_reminder_limit');
  const today=R.dayUTC(now);
  const snapshot=await db.collectionGroup('academy_training_reminder_subscriptions')
    .where('status','==','armed').where('remindOn','<=',today)
    .orderBy('remindOn').limit(limit).get();
  const result={processed:0,delivered:0,skipped:0,failed:0};
  for(const doc of snapshot.docs){
    result.processed++;
    try{
      const uid=L.identifier(doc.data().studentUid,L.UID);
      let user=null;
      try{user=await fetchUser(uid);}catch(err){
        if(err?.code!=='auth/user-not-found')throw err;
      }
      const status=await processDueReminder({db,ref:doc.ref,user,now,serverTimestamp});
      if(status==='delivered')result.delivered++;
      if(status==='skipped')result.skipped++;
    }catch(err){
      result.failed++;
      // The scheduler logs the details without leaking user identifiers.
    }
  }
  return result;
}
module.exports={runTrainingReminder,processDueReminder,runDueReminders,read};
