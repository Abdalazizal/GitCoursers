'use strict';
const {txAll}=require('./tx_all.cjs');
/** V6.39: Institution-only, unique-student, enrollment-backed completion rate.
 * Each transaction reads <= 2 current membership candidates. A final result
 * exists only after the complete bounded roster is scanned under stable epochs.
 * This is an INTERNAL lesson-approval rate, not an official grade or credential.
 */
const L=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const B=require('./academy_completion_batch_logic.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Department=require('./academy_department_enterprise_transaction.cjs');
const {employeeProof,record}=require('./academy_lesson_completion_transaction.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const {hasCompletedUnit}=require('./academy_unit_prerequisites.cjs');
const R=require('./academy_unit_cohort_rate_logic.cjs');
const HEX=/^[a-f0-9]{64}$/;
function requireInteger(value,min,max,code){
  if(!Number.isSafeInteger(value)||value<min||value>max)throw Error(code);
  return value;
}
async function readGuards(tx,root,anc,cohortId){
  const cRef=root.collection('academy_department_cohort_counters').doc(cohortId);
  const aRef=root.collection('academy_program_admissions').doc(anc.program.recordId);
  const operational=root.collection('academy_department_records');
  const [counterSnap,admissionSnap,cohortSnap]=await txAll([
    tx.get(cRef),tx.get(aRef),tx.get(operational.doc(cohortId)),
  ]);
  const count=counterSnap.exists?counterSnap.data():{};
  const admission=admissionSnap.exists?admissionSnap.data():{};
  const cohort=cohortSnap.exists?cohortSnap.data():null;
  if(!cohort||cohort.recordId!==cohortId||cohort.institutionId!==root.id||
    cohort.departmentId!==anc.department.recordId||cohort.type!=='cohort'||
    cohort.current?.active!==true||cohort.current.trackId!==anc.track.recordId||
    cohort.current.specializationId!==anc.discipline.recordId)
    throw Error('unit_rate_cohort_not_active');
  const termId=D.assertId(cohort.current.termId);
  const termSnap=await tx.get(operational.doc(termId));
  const term=termSnap.exists?termSnap.data():null;
  if(!term||term.type!=='term'||term.recordId!==termId||
    term.institutionId!==root.id||term.current?.active!==true||
    term.departmentId!==anc.department.recordId)
    throw Error('unit_rate_term_not_active');
  const [catalogEpoch,completionEpoch]=await txAll([
    B.getEpoch(tx,root,anc.course.recordId),
    B.getEpoch(tx,root,anc.course.recordId,R.cohortEpochId(anc.course.recordId,cohortId)),
  ]);
  return {
    courseRevision:requireInteger(anc.course.revision,1,100000000,'unit_rate_course_invalid'),
    catalogEpoch,completionEpoch,
    enrollmentEpoch:requireInteger(count.enrollmentReportEpoch??0,0,100000000,'unit_rate_enrollment_epoch_invalid'),
    admissionEpoch:requireInteger(admission.admissionReportEpoch??0,0,100000000,'unit_rate_admission_epoch_invalid'),
    activeCount:requireInteger(count.activeEnrolled??0,0,R.MAX_STUDENTS,'unit_rate_cohort_too_large'),
    cohortRevision:requireInteger(cohort.revision,1,100000000,'unit_rate_cohort_invalid'),
    termId,termRevision:requireInteger(term.revision,1,100000000,'unit_rate_term_invalid'),
  };
}
function matches(row,guards){
  return ['courseRevision','catalogEpoch','completionEpoch',
    'enrollmentEpoch','admissionEpoch','activeCount','cohortRevision',
    'termId','termRevision'].every(key=>row[key]===guards[key]);
}
async function runUnitCohortRate({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>1300||
    Object.keys(input).some(k=>!['action','institutionId','courseId','unitId',
      'cohortId','expectedRevision','operation'].includes(k)))throw Error('invalid_unit_rate_request');
  const inst=L.identifier(input.institutionId,L.INST);
  const courseId=L.identifier(input.courseId),unitId=L.identifier(input.unitId),
    cohortId=L.identifier(input.cohortId);
  const action=input.operation;
  if(!['status','start','advance'].includes(action))throw Error('invalid_unit_rate_action');
  L.member(auth,inst,['admin']);
  const root=db.collection('institutions').doc(inst),
    states=root.collection('academy_unit_cohort_rate_scans'),
    events=root.collection('academy_unit_cohort_rate_audit');
  const sid=R.id(courseId,unitId,cohortId,auth.uid);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    if(!anc.course.outline.some(x=>x.id===unitId))throw Error('unit_not_found');
    // Cohort-rate reports require an approval grant, even when the roster is empty.
    const grantSnap=await tx.get(root.collection('academy_department_access').doc(
      Department.accessKey(anc.department.recordId,auth.uid)));
    D.assertAccess(auth,grantSnap.exists?grantSnap.data():null,
      anc.department.recordId,'approve');
    const guards=await readGuards(tx,root,anc,cohortId);
    const stateRef=states.doc(sid),existingSnap=await tx.get(stateRef);
    const old=existingSnap.exists?R.validate(existingSnap.data(),sid,inst,
      courseId,unitId,cohortId,auth.uid):null;
    if(old){
      const auditSnap=await tx.get(events.doc(`${sid}_r${old.revision}`));
      if(!auditSnap.exists||auditSnap.data()?.recordId!==sid||
        auditSnap.data()?.revision!==old.revision||
        auditSnap.data()?.digest!==L.digest(old))throw Error('unit_rate_audit_failed');
    }
    const ms=now().getTime();
    requireInteger(ms,1,Number.MAX_SAFE_INTEGER,'invalid_server_clock');
    const current=old&&ms<old.expiresAt&&matches(old,guards);
    if(action==='status')return {report:R.publicState(old,ms,!!current),
      current:!!current,scope:R.SCOPE};
    if(action==='start'){
      if(input.expectedRevision!==(old?.revision||0))throw Error('revision_conflict');
      if(old&&current)throw Error('unit_rate_scan_already_current');
      // Low-read pages for <=25 lessons, wider pages for large signed-unit proofs.
      const unitProbe=await tx.get(root.collection('academy_catalog')
        .where('parentId','==',courseId).where('type','==','lesson')
        .where('unitId','==',unitId).where('status','==','published').limit(26));
      const largeUnit=unitProbe.size>25;
      const pageSize=largeUnit?R.LARGE_PAGE:R.PAGE;
      const next={recordId:sid,institutionId:inst,courseId,unitId,cohortId,
        actorUid:auth.uid,status:'scanning',revision:(old?.revision||0)+1,
        ...guards,verifiedEnrolled:0,completedCount:0,excludedUnadmitted:0,
        candidates:0,pages:0,pageSize,largeUnit,cursor:null,
        pendingUid:null,pendingMemberId:null,pendingEnrollmentRecordId:null,
        pendingLessonCursor:null,pendingLessonsScanned:0,
        completedAtUtc:null,expiresAt:ms+86400000};
      save(next);return {report:R.publicState(next,ms,true),current:true,scope:R.SCOPE};
    }
    if(!old||!current)throw Error('unit_rate_stale_restart_required');
    if(input.expectedRevision!==old.revision)throw Error('revision_conflict');
    if(old.status!=='scanning')throw Error('unit_rate_already_completed');
    if(old.pages>=R.MAX_PAGES)throw Error('unit_rate_page_limit');
    if(old.pendingUid!==null){
      // Large unit without a pre-signed student proof: inspect the actual lesson
      // approvals in bounded pages, not simply mark that student incomplete.
      // Source epochs, registration and admin grant are checked on EVERY page.
      const proof=await employeeProof(tx,root,auth,anc,cohortId,old.pendingUid,'approve');
      if(proof.enrollmentRecordId!==old.pendingEnrollmentRecordId)
        throw Error('unit_rate_pending_enrollment_changed');
      let lessons=root.collection('academy_catalog').where('parentId','==',courseId)
        .where('type','==','lesson').where('unitId','==',unitId)
        .where('status','==','published').orderBy('__name__');
      if(old.pendingLessonCursor)lessons=lessons.startAfter(old.pendingLessonCursor);
      const page=await tx.get(lessons.limit(R.LESSON_PAGE+1));
      const batch=page.docs.slice(0,R.LESSON_PAGE);
      if(!batch.length||old.pendingLessonsScanned+batch.length>R.MAX_LESSONS)
        throw Error('unit_rate_lesson_limit');
      let approved=true;
      for(const lessonDoc of batch){
        const lesson=lessonDoc.data();
        if(!lesson||lesson.recordId!==lessonDoc.id||lesson.institutionId!==inst||
          lesson.parentId!==courseId||lesson.type!=='lesson'||lesson.unitId!==unitId||
          lesson.status!=='published'||!Number.isSafeInteger(lesson.revision)||lesson.revision<1)
          throw Error('unit_rate_lesson_integrity_failed');
        const completionId=H.entryId('lesson',courseId,lessonDoc.id,cohortId,
          proof.enrollmentRecordId,old.pendingUid);
        const completion=await record(tx,root.collection('academy_lesson_completions'),
          root.collection('academy_lesson_completion_audit'),completionId,inst,'lesson');
        if(!completion||completion.studentUid!==old.pendingUid||
          completion.enrollmentRecordId!==proof.enrollmentRecordId||
          completion.cohortId!==cohortId||completion.courseId!==courseId||
          completion.lessonId!==lessonDoc.id||completion.status!=='approved'||
          completion.lessonRevision!==lesson.revision||
          completion.courseRevision!==anc.course.revision){approved=false;break;}
      }
      const nextPageNeeded=approved&&page.size>R.LESSON_PAGE;
      const checked=old.pendingLessonsScanned+batch.length;
      const finalized=!nextPageNeeded;
      const candidates=old.candidates+(finalized?1:0);
      if(finalized&&candidates>R.MAX_STUDENTS)throw Error('unit_rate_student_limit');
      const complete=finalized&&candidates===guards.activeCount;
      const next={...old,revision:old.revision+1,pages:old.pages+1,
        candidates,verifiedEnrolled:old.verifiedEnrolled+(finalized?1:0),
        completedCount:old.completedCount+(finalized&&approved?1:0),
        cursor:finalized?old.pendingMemberId:old.cursor,
        pendingUid:finalized?null:old.pendingUid,
        pendingMemberId:finalized?null:old.pendingMemberId,
        pendingEnrollmentRecordId:finalized?null:old.pendingEnrollmentRecordId,
        pendingLessonCursor:finalized?null:batch.at(-1).id,
        pendingLessonsScanned:finalized?0:checked,
        status:complete?'completed':'scanning',
        completedAtUtc:complete?new Date(ms).toISOString():null};
      save(next);return {report:R.publicState(next,ms,true),current:true,scope:R.SCOPE};
    }
    let q=root.collection('academy_department_memberships')
      .where('cohortId','==',cohortId).where('active','==',true).orderBy('__name__');
    if(old.cursor)q=q.startAfter(old.cursor);
    const snap=await tx.get(q.limit(old.pageSize+1));
    const rows=snap.docs.slice(0,old.pageSize);
    let verifiedEnrolled=old.verifiedEnrolled,completedCount=old.completedCount,
      excludedUnadmitted=old.excludedUnadmitted;
    for(const doc of rows){
      const m=doc.data();
      if(!HEX.test(doc.id)||!m||m.cohortId!==cohortId||m.active!==true||
        m.departmentId!==anc.department.recordId||!L.UID.test(m.studentUid||'')||
        m.recordId!==D.assertId(m.recordId)||
        doc.id!==D.enrollmentKey(anc.department.recordId,cohortId,m.studentUid))
        throw Error('unit_rate_membership_integrity_failed');
      let proof;
      try{proof=await employeeProof(tx,root,auth,anc,cohortId,m.studentUid,'approve');}
      catch(e){
        // Only an explicitly withdrawn/absent programme admission is excluded.
        // Broken enrollment or audit evidence is NOT silently counted or skipped.
        if(e?.message==='program_admission_required'){excludedUnadmitted++;continue;}
        throw e;
      }
      if(proof.enrollmentRecordId!==m.recordId)
        throw Error('unit_rate_membership_binding_failed');
      const alreadyVerified=await hasCompletedUnit(tx,root,anc.course,unitId,
        m.studentUid,cohortId,proof);
      if(old.largeUnit&&!alreadyVerified){
        // Defer this member until their published lessons have been inspected.
        // No student is added to the denominator or labelled incomplete yet.
        if(rows.length!==1)throw Error('unit_rate_large_page_limit');
        const next={...old,revision:old.revision+1,pages:old.pages+1,
          pendingUid:m.studentUid,pendingMemberId:doc.id,
          pendingEnrollmentRecordId:proof.enrollmentRecordId,
          pendingLessonCursor:null,pendingLessonsScanned:0};
        save(next);return {report:R.publicState(next,ms,true),current:true,scope:R.SCOPE};
      }
      verifiedEnrolled++;
      if(alreadyVerified)completedCount++;
    }
    const candidates=old.candidates+rows.length,complete=snap.size<=old.pageSize;
    if(candidates>R.MAX_STUDENTS)throw Error('unit_rate_student_limit');
    if(complete&&candidates!==guards.activeCount)
      throw Error('unit_rate_roster_counter_mismatch');
    const next={...old,revision:old.revision+1,
      status:complete?'completed':'scanning',verifiedEnrolled,completedCount,
      excludedUnadmitted,candidates,pages:old.pages+1,
      cursor:rows.length?rows.at(-1).id:old.cursor,
      completedAtUtc:complete?new Date(ms).toISOString():null};
    save(next);
    return {report:R.publicState(next,ms,true),current:true,scope:R.SCOPE};
    function save(next){
      if(old)tx.set(stateRef,{...next,updatedAt:serverTimestamp()});
      else tx.create(stateRef,{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
      tx.create(events.doc(`${sid}_r${next.revision}`),{
        recordId:sid,revision:next.revision,digest:L.digest(next),
        actorUid:auth.uid,action,at:serverTimestamp(),schemaVersion:1});
    }
  });
}
module.exports={runUnitCohortRate,readGuards,matches};
