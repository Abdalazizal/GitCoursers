'use strict';
const D=require('./academy_learning_hall_discussion_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Prereq=require('./academy_prerequisite_access.cjs');
const Policies=require('./academy_learning_hall_policy_transaction.cjs');
const Studio=require('./academy_lesson_studio_transaction.cjs');

async function authorization(tx,root,auth,r,role){
  const ctx={root},anc=await T.ancestry(tx,root,r.institutionId,r.lessonId);
  if(anc.course.recordId!==r.courseId)throw Error('discussion_course_mismatch');
  if(role==='student'){
    const {proof}=await T.learner(tx,ctx,auth,anc,r.cohortId);
    const result=await Prereq.evaluateTarget(tx,root,anc.course,'lesson',r.lessonId,
      auth.uid,r.cohortId,proof);
    if(!result.allowed)throw Error('prerequisite_not_completed');
    const policy=await Policies.getEffective(tx,root,r.institutionId,r.courseId,r.lessonId);
    if(!policy.settings.allowStudentComments)throw Error('discussion_disabled_by_policy');
    return {proof};
  }
  await Studio.authorization(tx,{root,catalog:root.collection('academy_catalog'),
    audit:root.collection('academy_audit')},auth,r.courseId,false);
  return {proof:null};
}
async function runLearningHallDiscussion({db,auth,input,now=()=>new Date(),authorize=authorization}){
  const r=D.request(input),role=L.member(auth,r.institutionId,['student','teacher','admin']);
  const root=db.collection('institutions').doc(r.institutionId);
  const thread=root.collection('academy_learning_hall_discussions').doc(
    D.threadId(r.courseId,r.lessonId,r.cohortId));
  const posts=thread.collection('items'),audit=root.collection('academy_learning_hall_discussion_audit');
  const quotas=root.collection('academy_learning_hall_discussion_quotas');
  const reports=root.collection('academy_learning_hall_discussion_reports');
  const reportAudit=root.collection('academy_learning_hall_discussion_report_audit');
  const clock=()=>{const value=now();if(!(value instanceof Date)||!Number.isFinite(value.getTime()))
    throw Error('invalid_server_clock');return value.toISOString();};
  return db.runTransaction(async tx=>{
    const {proof}=await authorize(tx,root,auth,r,role);
    if(role==='student'&&(!proof||typeof proof.enrollmentRecordId!=='string'))
      throw Error('discussion_enrollment_required');
    if(r.action==='list'){
      // Cursor is a Firestore document ID, never an arbitrary query or large scan.
      let query=posts.orderBy('__name__');
      if(r.afterId)query=query.startAfter(posts.doc(r.afterId));
      const snapshot=await tx.get(query.limit(41));
      const page=snapshot.docs.slice(0,40);
      const visible=[];
      for(const doc of page){
        const row=D.validatePost(doc.data(),doc.id,r);
        const receipt=await tx.get(audit.doc(`${doc.id}_r${row.revision}`));
        if(!receipt.exists||receipt.data().digest!==D.digest(row)||
          receipt.data().revision!==row.revision)throw Error('discussion_audit_integrity_failed');
        if(role!=='student'||row.status==='published'||row.ownerUid===auth.uid)
          visible.push(D.publicPost(row,role!=='student',auth.uid));
      }
      return {items:visible,nextPage:snapshot.docs.length>40?page.at(-1).id:null,
        scope:D.PUBLIC_SCOPE};
    }
    if(r.action==='reports'){
      if(role==='student')throw Error('permission_denied');
      const snapshot=await tx.get(reports.where('threadId','==',thread.id).limit(80));
      const items=[];
      for(const doc of snapshot.docs){
        const row=doc.data();
        if(row.id!==doc.id||row.threadId!==thread.id||row.institutionId!==r.institutionId||
          !Number.isSafeInteger(row.revision)||row.revision<1||
          !['unreviewed','confirmed','dismissed'].includes(row.status))
          throw Error('discussion_report_integrity_failed');
        const receipt=await tx.get(reportAudit.doc(`${row.id}_r${row.revision}`));
        if(!receipt.exists||receipt.data().digest!==D.digest(row))
          throw Error('discussion_report_audit_integrity_failed');
        items.push({id:row.id,postId:row.postId,reason:row.reason,status:row.status,
          revision:row.revision,createdAt:row.createdAt});
      }
      return {items,scope:D.PUBLIC_SCOPE};
    }
    if(r.action==='resolveReport'){
      if(role==='student')throw Error('permission_denied');
      const ref=reports.doc(r.reportId),snap=await tx.get(ref);
      if(!snap.exists)throw Error('discussion_report_missing');
      const old=snap.data();
      if(old.id!==r.reportId||old.threadId!==thread.id||old.institutionId!==r.institutionId||
        old.status!=='unreviewed'||old.revision!==r.expectedRevision)
        throw Error('revision_conflict');
      const receipt=await tx.get(reportAudit.doc(`${r.reportId}_r${old.revision}`));
      if(!receipt.exists||receipt.data().digest!==D.digest(old))
        throw Error('discussion_report_audit_integrity_failed');
      const stamp=clock(),next={...old,revision:old.revision+1,
        status:r.decision==='confirm'?'confirmed':'dismissed',
        reviewerUid:auth.uid,decisionReason:r.reason.trim(),reviewedAt:stamp};
      tx.set(ref,next);
      tx.create(reportAudit.doc(`${r.reportId}_r${next.revision}`),{
        id:r.reportId,revision:next.revision,digest:D.digest(next),actorUid:auth.uid,at:stamp});
      return {resolved:true,status:next.status,scope:D.PUBLIC_SCOPE};
    }
    if(r.action==='post'){
      if(role!=='student')throw Error('permission_denied');
      const time=clock(),day=time.slice(0,10);
      const quotaId=`dq_${D.hash([auth.uid,r.courseId,r.lessonId,r.cohortId,day].join('|')).slice(0,48)}`;
      const quotaRef=quotas.doc(quotaId),qsnap=await tx.get(quotaRef),count=qsnap.exists?qsnap.data().count:0;
      if(qsnap.exists&&(qsnap.data().ownerUid!==auth.uid||qsnap.data().day!==day||
        !Number.isSafeInteger(count)||count<1||count>10))throw Error('discussion_quota_integrity_failed');
      if(count>=10)throw Error('discussion_daily_limit');
      const ref=posts.doc(),row={id:ref.id,institutionId:r.institutionId,
        courseId:r.courseId,lessonId:r.lessonId,cohortId:r.cohortId,
        ownerUid:auth.uid,enrollmentRecordId:proof.enrollmentRecordId,
        schemaVersion:1,scope:D.PUBLIC_SCOPE,revision:1,status:'pending',
        text:D.validateText(r.text),createdAt:time,updatedAt:time};
      tx.create(ref,row);
      tx.create(audit.doc(`${ref.id}_r1`),{id:ref.id,revision:1,digest:D.digest(row),
        action:'post',actorUid:auth.uid,at:time});
      tx.set(quotaRef,{ownerUid:auth.uid,day,count:count+1});
      return {item:D.publicPost(row,false,auth.uid),scope:D.PUBLIC_SCOPE};
    }
    const ref=posts.doc(r.postId),snap=await tx.get(ref);
    if(!snap.exists)throw Error('discussion_post_missing');
    const old=D.validatePost(snap.data(),r.postId,r);
    const receipt=await tx.get(audit.doc(`${r.postId}_r${old.revision}`));
    if(!receipt.exists||receipt.data().digest!==D.digest(old)||
      receipt.data().revision!==old.revision||receipt.data().id!==r.postId)
      throw Error('discussion_audit_integrity_failed');
    if(r.action==='report'){
      if(role!=='student'||old.status!=='published'||old.ownerUid===auth.uid)
        throw Error('permission_denied');
      const reportId=`dr_${D.hash([r.postId,auth.uid].join('|')).slice(0,48)}`;
      const reportRef=reports.doc(reportId),found=await tx.get(reportRef);
      if(found.exists)throw Error('discussion_report_duplicate');
      const stamp=clock(),report={id:reportId,postId:r.postId,threadId:thread.id,
        institutionId:r.institutionId,reporterUid:auth.uid,reason:r.reason.trim(),
        createdAt:stamp,status:'unreviewed',revision:1};
      tx.create(reportRef,report);
      tx.create(reportAudit.doc(`${reportId}_r1`),{id:reportId,revision:1,
        digest:D.digest(report),actorUid:auth.uid,at:stamp});
      return {reported:true,scope:D.PUBLIC_SCOPE};
    }
    if(old.revision!==r.expectedRevision)throw Error('revision_conflict');
    if(old.revision>=100000)throw Error('invalid_discussion_revision');
    if(r.action==='edit'||r.action==='remove'){
      if(role!=='student'||old.ownerUid!==auth.uid||old.status!=='pending'||
        old.enrollmentRecordId!==proof.enrollmentRecordId)throw Error('permission_denied');
    }else if(r.action==='moderate'){
      if(role==='student'||old.status==='deleted')throw Error('permission_denied');
      if(r.decision==='approve'&&old.status!=='pending')throw Error('discussion_review_transition_invalid');
      if(r.decision==='reject'&&old.status!=='pending')throw Error('discussion_review_transition_invalid');
      if(r.decision==='hide'&&old.status!=='published')throw Error('discussion_review_transition_invalid');
    }else if(r.action==='feature'){
      if(role==='student')throw Error('permission_denied');
      if(old.status!=='published'||(r.decision==='feature')===(old.featured===true))
        throw Error('discussion_feature_transition_invalid');
    }
    const time=clock(),row={...old,revision:old.revision+1,updatedAt:time};
    if(r.action==='edit')row.text=D.validateText(r.text);
    if(r.action==='remove'){row.text='';row.status='deleted';}
    if(r.action==='moderate'){
      row.status={approve:'published',reject:'rejected',hide:'hidden'}[r.decision];
      row.reviewedBy=auth.uid;row.moderationReason=r.reason.trim();
      if(row.status!=='published')row.featured=false;
    }
    if(r.action==='feature'){
      row.featured=r.decision==='feature';row.featuredBy=auth.uid;
      row.featureReason=r.reason.trim();row.featuredAt=time;
    }
    tx.set(ref,row);
    tx.create(audit.doc(`${r.postId}_r${row.revision}`),{
      id:r.postId,revision:row.revision,digest:D.digest(row),
      action:['moderate','feature'].includes(r.action)?r.decision:r.action,
      actorUid:auth.uid,at:time});
    return {item:D.publicPost(row,role!=='student',auth.uid),scope:D.PUBLIC_SCOPE};
  });
}
module.exports={authorization,runLearningHallDiscussion};
