'use strict';
/** Audit-backed cohort scanning and privileged roster selectors. One learner per
 * transaction avoids Firestore read/time limits and keeps saved progress restartable.
 */
const G=require('./academy_competencies_logic.cjs');
const S=require('./academy_competency_cohort_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const Skill=require('./academy_competencies_transaction.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const Gate=require('./academy_lesson_access_logic.cjs');
const Prereq=require('./academy_unit_prerequisites.cjs');
const Unit=require('./academy_unit_cohort_rate_transaction.cjs');
const Dept=require('./academy_department_enterprise_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const HEX=/^[a-f0-9]{64}$/;
const History=require('./academy_competency_history.cjs');
const KEYS=new Set(['action','institutionId','courseId','competencyId','cohortId','cursor','expectedRevision','enabled']);
async function permission(tx,root,anc,auth,right){
  if(auth.token.role==='student')throw Error('permission_denied');
  if(auth.token.role==='teacher'){
    if(right==='approve'||anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
  }
  const ref=root.collection('academy_department_access')
    .doc(Dept.accessKey(anc.department.recordId,auth.uid));
  const snap=await tx.get(ref);
  D.assertAccess(auth,snap.exists?snap.data():null,anc.department.recordId,right);
}
async function epochRead(tx,root,courseId,cohortId){
  const ref=root.collection('academy_competency_evidence_epochs').doc(S.epochKey(courseId,cohortId));
  const snap=await tx.get(ref),row=snap.exists?snap.data():null;
  if(row&&(row.courseId!==courseId||row.cohortId!==cohortId||
    !S.integer(row.revision,1)))throw Error('competency_evidence_epoch_integrity_failed');
  return row?.revision||0;
}
/** Called inside the ORIGINAL quiz attempt transaction; new attempts bump the
 * cohort epoch atomically. A completed aggregate becomes stale immediately. */
async function bumpEvidenceEpoch(tx,root,courseId,cohortId,stamp){
  const key=S.epochKey(courseId,cohortId),ref=root.collection('academy_competency_evidence_epochs').doc(key);
  const snap=await tx.get(ref),row=snap.exists?snap.data():null;
  if(row&&(row.courseId!==courseId||row.cohortId!==cohortId||!S.integer(row.revision,1,99999999)))
    throw Error('competency_evidence_epoch_integrity_failed');
  const next={recordId:key,courseId,cohortId,revision:(row?.revision||0)+1,updatedAt:stamp()};
  if(row)tx.set(ref,next);else tx.create(ref,next);
  return next.revision;
}
async function source(tx,db,root,anc,competencyId,now){
  const c=Skill.context(db,root.id);
  const s=await Skill.record(tx,c,competencyId,root.id,anc.course.recordId);
  if(!s||s.status!=='published')throw Error('competency_not_published');
  const parts=[['competency',competencyId,G.digest(s)]],quizzes=new Map(),lessons=new Map(),deps=[];
  for(const depId of s.prerequisiteIds){
    const dep=await Skill.record(tx,c,depId,root.id,anc.course.recordId);
    if(!dep||dep.status!=='published')throw Error('competency_prerequisite_stale');
    deps.push(dep);parts.push(['prerequisite',depId,G.digest(dep)]);
  }
  const all=[s,...deps];
  for(const skill of all){
    for(const lessonId of skill.lessonIds){
      if(lessons.has(lessonId))continue;
      const doc=await tx.get(root.collection('academy_catalog').doc(lessonId));
      const lesson=doc.exists?doc.data():null;
      if(!lesson||lesson.recordId!==lessonId||lesson.type!=='lesson'||
        lesson.institutionId!==root.id||lesson.parentId!==anc.course.recordId||
        lesson.status!=='published'||!Gate.isAvailable(lesson,anc.course,now()))
        throw Error('competency_cohort_lesson_unavailable');
      lessons.set(lessonId,lesson);parts.push(['lesson',lessonId,L.digest(lesson)]);
    }
    for(const quizId of skill.quizIds){
      if(quizzes.has(quizId))continue;
      const quiz=await P.quizRow(tx,P.context(db,root.id),quizId);
      if(quiz.status!=='published'||!skill.lessonIds.includes(quiz.lessonId))
        throw Error('competency_cohort_quiz_stale');
      quizzes.set(quizId,quiz);parts.push(['quiz',quizId,L.digest(quiz)]);
    }
  }
  return {skill:s,dependencies:deps,lessons,quizzes,
    sourceFingerprint:S.fingerprint(parts)};
}
async function evaluate(tx,db,root,anc,auth,cohortId,uid,proof,resources){
  let unlocked=true;
  for(const lessonId of resources.skill.lessonIds){
    try{await Prereq.assertLessonUnlocked(tx,root,anc.course,resources.lessons.get(lessonId),
      uid,cohortId,proof);}catch(e){
      if(/^(unit|lesson|previous|prerequisite|course)/.test(String(e?.message)))unlocked=false;
      else throw e;
    }
  }
  const all=[resources.skill,...resources.dependencies],scores=new Map();
  for(const skill of all){
    const found=[];
    for(const quizId of skill.quizIds){
      const {row}=await P.attemptRow(tx,P.context(db,root.id),quizId,uid);
      // A verified historical attempt from a prior enrollment is valid evidence
      // for that old enrollment, but must NOT count for the current cohort.
      if(row&&row.cohortId===cohortId&&row.enrollmentRecordId===proof.enrollmentRecordId)
        found.push({quizId,bestPercentage:row.bestPercentage});
    }
    scores.set(skill.competencyId,G.mastery(skill,found));
  }
  const main=scores.get(resources.skill.competencyId);
  const blocked=!unlocked||resources.dependencies.some(dep=>
    !scores.get(dep.competencyId).mastered);
  return {complete:main.complete,mastered:main.mastered&&!blocked,
    blockedPrerequisite:blocked,score:main.score};
}
async function run({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>1500||Object.keys(input).some(k=>!KEYS.has(k)))
    throw Error('invalid_competency_cohort_request');
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId);
  L.member(auth,inst,['admin','teacher']);
  const action=input.action;
  if(!['cohortDirectory','cohortStudents','cohortRateStart','cohortRateAdvance','cohortRateStatus','cohortRateAuto']
    .includes(action))throw Error('invalid_competency_cohort_action');
  const root=db.collection('institutions').doc(inst),cursor=input.cursor==null?null:G.id(input.cursor);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    const isReport=action.startsWith('cohortRate');
    await permission(tx,root,anc,auth,isReport?'approve':action==='cohortStudents'?'edit':'view');
    if(action==='cohortDirectory'){
      let query=root.collection('academy_department_records')
        .where('departmentId','==',anc.department.recordId).where('type','==','cohort')
        .orderBy('__name__');
      if(cursor)query=query.startAfter(cursor);
      const result=await tx.get(query.limit(21));
      const items=[];
      for(const doc of result.docs.slice(0,20)){
        const row=doc.data();
        if(row.recordId!==doc.id||row.institutionId!==inst||
          row.departmentId!==anc.department.recordId||row.type!=='cohort')
          throw Error('competency_cohort_directory_integrity_failed');
        if(row.current?.active!==true||row.current?.trackId!==anc.track.recordId||
           row.current?.specializationId!==anc.discipline.recordId)continue;
        items.push({id:doc.id,title:row.current.title||doc.id});
      }
      return {items,hasMore:result.size>20,nextCursor:result.size>20?result.docs[19].id:null,
        scope:'privileged_active_cohorts_page'};
    }
    const cohortId=G.id(input.cohortId);
    if(action==='cohortStudents'){
      let query=root.collection('academy_department_memberships')
        .where('cohortId','==',cohortId).where('active','==',true).orderBy('__name__');
      if(cursor){if(!HEX.test(cursor))throw Error('invalid_competency_cohort_cursor');
        query=query.startAfter(cursor);}
      const result=await tx.get(query.limit(6)),items=[];
      const linked=await Skill.record(tx,Skill.context(db,inst),
        G.id(input.competencyId),inst,courseId);
      if(!linked||linked.status!=='published')throw Error('competency_not_published');
      const lessonId=G.id(linked.lessonIds[0]);
      const lessonSnap=await tx.get(root.collection('academy_catalog').doc(lessonId));
      const lesson=lessonSnap.exists?lessonSnap.data():null;
      if(!lesson||lesson.recordId!==lessonId||lesson.parentId!==courseId||
         lesson.status!=='published')throw Error('competency_cohort_lesson_unavailable');
      for(const doc of result.docs.slice(0,5)){
        const m=doc.data();
        if(!HEX.test(doc.id)||!m||m.cohortId!==cohortId||m.active!==true||
          m.departmentId!==anc.department.recordId||
          doc.id!==D.enrollmentKey(anc.department.recordId,cohortId,m.studentUid))
          throw Error('competency_cohort_membership_integrity_failed');
        try{
          const proof=await Proof.employeeProof(tx,root,auth,{...anc,lesson},cohortId,m.studentUid,
            auth.token.role==='teacher'?'viewCohort':'approve');
          if(proof.enrollmentRecordId!==m.recordId)throw Error('competency_membership_binding_failed');
        }catch(e){if(e.message==='program_admission_required')continue;throw e;}
        items.push({studentUid:m.studentUid,enrollmentId:m.recordId});
      }
      return {items,hasMore:result.size>5,nextCursor:result.size>5?result.docs[4].id:null,
        scope:'privileged_verified_admitted_enrolled_students_page'};
    }
    L.member(auth,inst,['admin']);
    const competencyId=G.id(input.competencyId),sid=S.key(courseId,competencyId,cohortId,auth.uid);
    const stateRef=root.collection('academy_competency_cohort_scans').doc(sid),
      audits=root.collection('academy_competency_cohort_scan_audit');
    const guards=await Unit.readGuards(tx,root,anc,cohortId);
    const quizEvidenceEpoch=await epochRead(tx,root,courseId,cohortId);
    const resources=await source(tx,db,root,anc,competencyId,now);
    const snap=await tx.get(stateRef),old=snap.exists?
      S.validate(snap.data(),sid,inst,courseId,competencyId,cohortId,auth.uid):null;
    if(old){
      const receipt=await tx.get(audits.doc(`${sid}_r${old.revision}`));
      if(!receipt.exists||receipt.data()?.recordId!==sid||
        receipt.data()?.revision!==old.revision||receipt.data()?.digest!==L.digest(old))
        throw Error('competency_cohort_scan_audit_failed');
    }
    const at=now().getTime();
    if(!S.integer(at,1,Number.MAX_SAFE_INTEGER))throw Error('invalid_server_clock');
    const current=!!old&&at<old.expiresAt&&old.sourceFingerprint===resources.sourceFingerprint&&
      old.quizEvidenceEpoch===quizEvidenceEpoch&&
      ['courseRevision','catalogEpoch','completionEpoch','enrollmentEpoch','admissionEpoch',
        'activeCount','cohortRevision','termId','termRevision'].every(k=>old[k]===guards[k]);
    if(action==='cohortRateStatus')return {report:S.publicState(old,current),current,scope:S.SCOPE};
    if(action==='cohortRateAuto'){
      if(typeof input.enabled!=='boolean')throw Error('invalid_competency_auto_setting');
      if(!old||old.status!=='scanning')throw Error('competency_cohort_scan_not_active');
      L.revision(input.expectedRevision,old.revision);
      if(input.enabled&&!current)throw Error('competency_cohort_scan_stale_restart_required');
      const next={...old,revision:old.revision+1,backgroundEnabled:input.enabled,
        backgroundError:'',backgroundUpdatedAtUtc:new Date(at).toISOString()};
      save(next);return {report:S.publicState(next,current),current,scope:S.SCOPE};
    }
    if(action==='cohortRateStart'){
      L.revision(input.expectedRevision,old?.revision||0);
      if(current&&old.status==='scanning')throw Error('competency_cohort_scan_already_current');
      const next={recordId:sid,institutionId:inst,courseId,competencyId,cohortId,
        actorUid:auth.uid,status:'scanning',revision:(old?.revision||0)+1,
        ...guards,quizEvidenceEpoch,sourceFingerprint:resources.sourceFingerprint,
        cursor:null,processed:0,eligible:0,excludedUnadmitted:0,
        evidenceComplete:0,mastered:0,blockedPrerequisite:0,scoreSum:0,
        pages:0,completedAtUtc:null,backgroundEnabled:false,backgroundError:'',
        backgroundUpdatedAtUtc:null,expiresAt:at+S.TTL_MS};
      save(next);return {report:S.publicState(next,true),current:true,scope:S.SCOPE};
    }
    if(!current)throw Error('competency_cohort_scan_stale_restart_required');
    if(old.status!=='scanning')throw Error('competency_cohort_scan_already_completed');
    L.revision(input.expectedRevision,old.revision);
    if(old.pages>=S.MAX_PAGES)throw Error('competency_cohort_scan_page_limit');
    let query=root.collection('academy_department_memberships')
      .where('cohortId','==',cohortId).where('active','==',true).orderBy('__name__');
    if(old.cursor)query=query.startAfter(old.cursor);
    const page=await tx.get(query.limit(2)),candidate=page.docs[0];
    let eligible=old.eligible,excluded=old.excludedUnadmitted,
      complete=old.evidenceComplete,mastered=old.mastered,blocked=old.blockedPrerequisite,
      scoreSum=old.scoreSum;
    if(candidate){
      const m=candidate.data();
      if(!HEX.test(candidate.id)||!m||m.cohortId!==cohortId||m.active!==true||
        m.departmentId!==anc.department.recordId||!L.UID.test(m.studentUid||'')||
        m.recordId!==D.assertId(m.recordId)||
        candidate.id!==D.enrollmentKey(anc.department.recordId,cohortId,m.studentUid))
        throw Error('competency_cohort_membership_integrity_failed');
      let proof;
      try{proof=await Proof.employeeProof(tx,root,auth,anc,cohortId,m.studentUid,'approve');}
      catch(e){if(e.message==='program_admission_required')excluded++;else throw e;}
      if(proof){
        if(proof.enrollmentRecordId!==m.recordId)throw Error('competency_membership_binding_failed');
        const result=await evaluate(tx,db,root,anc,auth,cohortId,m.studentUid,proof,resources);
        eligible++;if(result.complete){complete++;scoreSum+=result.score;}
        if(result.mastered)mastered++;
        if(result.blockedPrerequisite)blocked++;
      }
    }
    const processed=old.processed+(candidate?1:0),done=page.size<=1;
    if(processed>S.MAX_MEMBERS||processed>old.activeCount||
      done&&processed!==old.activeCount)throw Error('competency_cohort_roster_counter_mismatch');
    const next={...old,revision:old.revision+1,pages:old.pages+1,
      status:done?'completed':'scanning',backgroundEnabled:done?false:old.backgroundEnabled===true,cursor:candidate?candidate.id:old.cursor,
      processed,eligible,excludedUnadmitted:excluded,evidenceComplete:complete,
      mastered,blockedPrerequisite:blocked,scoreSum,
      completedAtUtc:done?new Date(at).toISOString():null};
    save(next);
    if(done)History.append(tx,root,next,serverTimestamp);
    return {report:S.publicState(next,true),current:true,scope:S.SCOPE};
    function save(next){
      if(old)tx.set(stateRef,{...next,updatedAt:serverTimestamp()});
      else tx.create(stateRef,{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
      tx.create(audits.doc(`${sid}_r${next.revision}`),{
        recordId:sid,revision:next.revision,digest:L.digest(next),actorUid:auth.uid,
        action,at:serverTimestamp(),schemaVersion:1});
    }
  });
}
module.exports={run,permission,epochRead,bumpEvidenceEpoch,source,evaluate};
