'use strict';
const E=require('./academy_competency_evidence_logic.cjs');
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Skill=require('./academy_competencies_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Gate=require('./academy_lesson_access_logic.cjs');
const Prereq=require('./academy_unit_prerequisites.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
function refs(root){return {items:root.collection('academy_competency_evidence'),
  audit:root.collection('academy_competency_evidence_audit')};}
async function get(tx,ref,audits,id,inst,course,skill,cohort){
  const snap=await tx.get(ref);if(!snap.exists)throw Error('competency_evidence_not_found');
  const r=E.expect(snap.data(),id,inst,course,skill,cohort);
  const receipt=await tx.get(audits.doc(`${id}_r${r.revision}`));
  if(!receipt.exists||receipt.data()?.recordId!==id||
    receipt.data()?.revision!==r.revision||receipt.data()?.digest!==E.digest(r))
    throw Error('competency_evidence_audit_failed');
  return r;
}
function record(tx,refs,row,stamp,auth,action,old){
  const item=refs.items.doc(row.recordId);
  if(old)tx.set(item,{...row,createdAt:old.createdAt,updatedAt:stamp()});
  else tx.create(item,{...row,createdAt:stamp(),updatedAt:stamp()});
  tx.create(refs.audit.doc(`${row.recordId}_r${row.revision}`),{
    recordId:row.recordId,revision:row.revision,digest:E.digest(row),
    actorUid:auth.uid,action,at:stamp()});
}
async function accessible(tx,db,root,anc,auth,skill,cohort,uid,now){
  if(auth.token.role==='student'){
    if(auth.uid!==uid)throw Error('permission_denied');
    let enrollment;
    for(const lessonId of skill.lessonIds){
      const snap=await tx.get(root.collection('academy_catalog').doc(lessonId));
      const lesson=snap.exists?snap.data():null;
      if(!lesson||lesson.recordId!==lessonId||lesson.parentId!==anc.course.recordId||
        lesson.status!=='published'||!Gate.isAvailable(lesson,anc.course,now()))
        throw Error('competency_evidence_lesson_locked');
      const result=await T.learner(tx,T.context(db,root.id),auth,{...anc,lesson},cohort);
      enrollment=result.proof;
      await Prereq.assertLessonUnlocked(tx,root,anc.course,lesson,uid,cohort,enrollment);
    }
    return enrollment;
  }
  await Cohort.permission(tx,root,anc,auth,'view');
  return Proof.employeeProof(tx,root,auth,anc,cohort,uid,
    auth.token.role==='teacher'?'viewCohort':'approve');
}
async function run({db,storage,input,auth,serverTimestamp,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>5000)throw Error('invalid_competency_evidence_request');
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId),
    competencyId=G.id(input.competencyId),cohortId=G.id(input.cohortId),
    role=L.member(auth,inst),action=input.action;
  if(!['evidencePrepare','evidenceFinalize','evidenceSubmit','evidenceReview',
    'evidenceList','evidencePreview','evidenceCancel','evidenceQuota',
    'evidenceRetentionRequest','evidenceRetentionApprove','evidenceRetentionReject',
    'evidenceRetentionHold','evidenceRetentionReleaseHold'].includes(action))throw Error('invalid_competency_evidence_action');
  const root=db.collection('institutions').doc(inst),coll=refs(root);
  if(action.startsWith('evidenceRetention'))return require('./academy_competency_retention_policy.cjs')
    .run({db,input,auth,serverTimestamp,now});
  if(action==='evidenceCancel')return require('./academy_competency_evidence_retention.cjs')
    .cancel({db,input,auth,serverTimestamp,now});
  if(action==='evidenceQuota'){
    if(role!=='student')throw Error('permission_denied');
    const criterionId=G.id(input.criterionId),quotaId=E.quotaKey(courseId,
      competencyId,cohortId,criterionId,auth.uid);
    return db.runTransaction(async tx=>{
      const snap=await tx.get(root.collection('academy_competency_evidence_quotas').doc(quotaId));
      const row=snap.exists?snap.data():null;
      if(row&&(row.recordId!==quotaId||row.studentUid!==auth.uid||
        row.courseId!==courseId||row.competencyId!==competencyId||
        row.cohortId!==cohortId||row.criterionId!==criterionId||
        !Number.isSafeInteger(row.reservedCount)||row.reservedCount<0||row.reservedCount>20))
        throw Error('competency_evidence_quota_integrity_failed');
      const today=now().toISOString().slice(0,10),active=row?.reservedCount||0,
        daily=row?.dailyStartUtc===today?row?.dailyReservations||0:0,
        total=row?.totalReservations??active;
      return {activeReservations:active,availableSlots:20-active,
        dailyRemaining:Math.max(0,25-daily),lifetimeRemaining:Math.max(0,1000-total),
        cleanupNotice:'slots_return_only_after_storage_deletion_is_confirmed',
        scope:'private_student_criterion_quota'};
    });
  }
  if(action==='evidencePrepare'){
    if(role!=='student')throw Error('permission_denied');
    const profile=E.details(input),criterionId=G.id(input.criterionId);
    return db.runTransaction(async tx=>{
      const anc=await C.courseAncestry(tx,root,inst,courseId);
      const skill=await Skill.record(tx,Skill.context(db,inst),competencyId,inst,courseId);
      if(!skill||skill.status!=='published'||!skill.rubric.some(x=>x.id===criterionId))
        throw Error('competency_evidence_criterion_not_published');
      await accessible(tx,db,root,anc,auth,skill,cohortId,auth.uid,now);
      const existing=await tx.get(coll.items.doc(profile.recordId));
      if(existing.exists)throw Error('competency_evidence_id_already_used');
      // A transactional per-student/criterion quota serializes concurrent
      // reservations. Avoid unbounded reserved objects and storage cost abuse.
      const quotaId=E.quotaKey(courseId,competencyId,cohortId,criterionId,auth.uid);
      const quotaRef=root.collection('academy_competency_evidence_quotas').doc(quotaId);
      const quotaSnap=await tx.get(quotaRef),old=quotaSnap.exists?quotaSnap.data():null;
      if(old&&(old.recordId!==quotaId||old.studentUid!==auth.uid||
        old.courseId!==courseId||old.competencyId!==competencyId||
        old.cohortId!==cohortId||old.criterionId!==criterionId||
        !Number.isSafeInteger(old.reservedCount)||old.reservedCount<0||old.reservedCount>20||
        (old.totalReservations!=null&&(!Number.isSafeInteger(old.totalReservations)||
          old.totalReservations<old.reservedCount||old.totalReservations>1000))||
        (old.dailyReservations!=null&&(!Number.isSafeInteger(old.dailyReservations)||
          old.dailyReservations<0||old.dailyReservations>25))))
        throw Error('competency_evidence_quota_integrity_failed');
      if((old?.reservedCount||0)>=20)throw Error('competency_evidence_limit_reached');
      const total=(old?.totalReservations??old?.reservedCount??0)+1;
      if(total>1000)throw Error('competency_evidence_lifetime_limit');
      const today=now().toISOString().slice(0,10);
      const daily=old?.dailyStartUtc===today?(old?.dailyReservations||0)+1:1;
      if(daily>25)throw Error('competency_evidence_daily_limit');
      const quota={recordId:quotaId,courseId,competencyId,cohortId,criterionId,
        studentUid:auth.uid,reservedCount:(old?.reservedCount||0)+1,
        totalReservations:total,dailyStartUtc:today,dailyReservations:daily,
        updatedAt:serverTimestamp()};
      if(old)tx.set(quotaRef,quota);else tx.create(quotaRef,quota);
      const row={...profile,institutionId:inst,courseId,competencyId,cohortId,
        criterionId,studentUid:auth.uid,status:'reserved',revision:1,
        reviewerUid:null,reviewReason:'',skillRevision:skill.revision};
      record(tx,coll,row,serverTimestamp,auth,action,null);
      return {item:E.publicRow(row),path:E.path(row)};
    });
  }
  const evidenceId=String(input.evidenceId||'');
  if(action!=='evidenceList'&&!E.EVIDENCE.test(evidenceId))throw Error('invalid_competency_evidence_id');
  if(action==='evidenceList'){
    const uid=role==='student'?auth.uid:input.studentUid==null?null:G.id(input.studentUid);
    const cursor=input.cursor==null?null:String(input.cursor);
    if(cursor&&!E.EVIDENCE.test(cursor))throw Error('invalid_competency_evidence_cursor');
    return db.runTransaction(async tx=>{
      const anc=await C.courseAncestry(tx,root,inst,courseId);
      const skill=await Skill.record(tx,Skill.context(db,inst),competencyId,inst,courseId);
      if(!skill||skill.status!=='published')throw Error('competency_not_published');
      if(role==='student')await accessible(tx,db,root,anc,auth,skill,cohortId,auth.uid,now);
      else await Cohort.permission(tx,root,anc,auth,'view');
      let query=coll.items.where('courseId','==',courseId)
        .where('competencyId','==',competencyId).where('cohortId','==',cohortId);
      if(uid)query=query.where('studentUid','==',uid);
      query=query.orderBy('__name__');if(cursor)query=query.startAfter(cursor);
      const page=await tx.get(query.limit(11)),items=[];
      for(const doc of page.docs.slice(0,10)){
        const row=await get(tx,coll.items.doc(doc.id),coll.audit,doc.id,inst,courseId,competencyId,cohortId);
        if(role==='teacher'&&anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
        if(role==='student'&&row.studentUid!==auth.uid)throw Error('permission_denied');
        items.push(E.publicRow(row));
      }
      return {items,hasMore:page.size>10,nextCursor:page.size>10?page.docs[9].id:null,
        scope:'private_formative_evidence_page_not_official_grade'};
    });
  }
  // First authorize before any costly Storage operation; revalidate inside
  // the final metadata write transaction to close revocation races.
  const preview=await db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    const skill=await Skill.record(tx,Skill.context(db,inst),competencyId,inst,courseId);
    if(!skill||skill.status!=='published')throw Error('competency_not_published');
    const row=await get(tx,coll.items.doc(evidenceId),coll.audit,evidenceId,inst,courseId,competencyId,cohortId);
    if(!skill.rubric.some(x=>x.id===row.criterionId))throw Error('competency_evidence_criterion_changed');
    if(role==='student')await accessible(tx,db,root,anc,auth,skill,cohortId,row.studentUid,now);
    else await Cohort.permission(tx,root,anc,auth,action==='evidenceReview'?'edit':'view');
    if(action==='evidencePreview')
      await require('./academy_competency_malware.cjs').assertClean(tx,root,row);
    return row;
  });
  if(action==='evidencePreview'){
    if(!['uploaded','submitted','approved','rejected'].includes(preview.status))
      throw Error('competency_evidence_not_uploaded');
    const file=storage.bucket().file(E.path(preview));
    const [metadata]=await file.getMetadata();
    if(Number(metadata.size)!==preview.sizeBytes||metadata.contentType!==preview.mimeType||
      metadata.metadata?.sha256!==preview.sha256||
      Object.keys(metadata.metadata||{}).some(k=>k.toLowerCase()==='firebasestoragedownloadtokens'&&metadata.metadata[k]))
      throw Error('competency_evidence_integrity_failed');
    const [url]=await file.getSignedUrl({action:'read',expires:Date.now()+120000});
    return {url,expiresInSeconds:120,mimeType:preview.mimeType,
      sha256:preview.sha256,
      warning:'short_lived_bearer_url_do_not_share'};
  }
  if(action==='evidenceFinalize'){
    if(role!=='student'||preview.studentUid!==auth.uid||preview.status!=='reserved')
      throw Error('competency_evidence_transition_denied');
    const file=storage.bucket().file(E.path(preview)),[meta]=await file.getMetadata();
    await E.streamVerify(file,preview,meta);await E.clearTokens(file,meta);
  }
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    const skill=await Skill.record(tx,Skill.context(db,inst),competencyId,inst,courseId);
    if(!skill||skill.status!=='published'||skill.revision!==preview.skillRevision)
      throw Error('competency_evidence_skill_changed');
    const prior=await get(tx,coll.items.doc(evidenceId),coll.audit,evidenceId,inst,courseId,competencyId,cohortId);
    if(prior.revision!==preview.revision||prior.status!==preview.status)
      throw Error('revision_conflict');
    L.revision(input.expectedRevision,prior.revision);
    if(action==='evidenceReview'){
      if(role==='student'||prior.status!=='submitted')throw Error('competency_evidence_transition_denied');
      await Cohort.permission(tx,root,anc,auth,'edit');
      if(role==='teacher'&&anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
      await accessible(tx,db,root,anc,auth,skill,cohortId,prior.studentUid,now);
      if(typeof input.accept!=='boolean')throw Error('invalid_competency_evidence_decision');
      if(input.accept===false&&(typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>400))
        throw Error('competency_evidence_review_reason_required');
    }else{
      if(role!=='student'||prior.studentUid!==auth.uid)throw Error('permission_denied');
      await accessible(tx,db,root,anc,auth,skill,cohortId,prior.studentUid,now);
      if(action==='evidenceFinalize')await require('./academy_competency_malware.cjs').assertClean(tx,root,prior);
      if(action==='evidenceFinalize'&&prior.status!=='reserved'||
        action==='evidenceSubmit'&&prior.status!=='uploaded')
        throw Error('competency_evidence_transition_denied');
    }
    const status=action==='evidenceFinalize'?'uploaded':action==='evidenceSubmit'?'submitted':
      input.accept?'approved':'rejected';
    const next={...prior,status,revision:prior.revision+1,
      reviewerUid:action==='evidenceReview'?auth.uid:null,
      reviewReason:action==='evidenceReview'&&!input.accept?input.reason.trim():'',
      ...(action==='evidenceReview'?{reviewedAtUtc:now().toISOString()}:{} )};
    record(tx,coll,next,serverTimestamp,auth,action,prior);
    return {item:E.publicRow(next)};
  });
}
module.exports={run,get,accessible};
