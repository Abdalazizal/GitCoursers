'use strict';
/** A resumable scan that proves ALL registered, active, admitted learners
 * before releasing small-group-safe rubric summaries. One learner per commit.
 */
const S=require('./academy_competency_cohort_gaps_logic.cjs');
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const Skill=require('./academy_competencies_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Unit=require('./academy_unit_cohort_rate_transaction.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
const Rubric=require('./academy_competency_rubric_transaction.cjs');
const R=require('./academy_competency_rubric_logic.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const HEX=/^[a-f0-9]{64}$/;
const ACTIONS=new Set(['cohortGapStart','cohortGapAdvance','cohortGapStatus','cohortGapExport','cohortGapAuto']);
const FIELDS=new Set(['action','institutionId','courseId','competencyId','cohortId',
  'expectedRevision','threshold','enabled']);
async function epochRead(tx,root,courseId,competencyId,cohortId){
  const key=S.epochKey(courseId,competencyId,cohortId),snap=await tx.get(root
    .collection('academy_competency_rubric_epochs').doc(key));
  const data=snap.exists?snap.data():null;
  if(data&&(data.recordId!==key||data.courseId!==courseId||
    data.competencyId!==competencyId||data.cohortId!==cohortId||
    !Number.isSafeInteger(data.revision)||data.revision<1||data.revision>99999999))
    throw Error('cohort_gap_rubric_epoch_invalid');
  return data?.revision||0;
}
async function bumpRubricEpoch(tx,root,courseId,competencyId,cohortId,stamp){
  const key=S.epochKey(courseId,competencyId,cohortId),ref=root
    .collection('academy_competency_rubric_epochs').doc(key);
  const snap=await tx.get(ref),old=snap.exists?snap.data():null;
  if(old&&(old.recordId!==key||old.courseId!==courseId||
    old.competencyId!==competencyId||old.cohortId!==cohortId||
    !Number.isSafeInteger(old.revision)||old.revision<1||old.revision>=99999999))
    throw Error('cohort_gap_rubric_epoch_invalid');
  const next={recordId:key,courseId,competencyId,cohortId,
    revision:(old?.revision||0)+1,updatedAt:stamp()};
  if(old)tx.set(ref,next);else tx.create(ref,next);
}
async function latestApproved(tx,root,courseId,skill,cohortId,studentUid,enrollmentId){
  const query=root.collection('academy_competency_rubric_assessments')
    .where('studentUid','==',studentUid).where('competencyId','==',skill.competencyId)
    .where('cohortId','==',cohortId).orderBy('__name__').limit(11);
  const snap=await tx.get(query);
  if(snap.size>10)throw Error('cohort_gap_cycles_limit_exceeded');
  let best=null;
  for(const doc of snap.docs){
    const row=await Rubric.assessment(tx,Rubric.collections(root),doc.id,root.id,courseId);
    if(!row||row.studentUid!==studentUid||row.cohortId!==cohortId||
      row.competencyId!==skill.competencyId||row.courseId!==courseId)
      throw Error('cohort_gap_rubric_scope_mismatch');
    // Prior cohort enrollments and prior skill revisions are not current evidence.
    if(row.status!=='approved'||row.enrollmentRecordId!==enrollmentId||
      row.competencyRevision!==skill.revision)continue;
    if(!best||row.cycle>best.cycle)best=row;
  }
  return best;
}
async function run({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>1400||
    Object.keys(input).some(k=>!FIELDS.has(k))||!ACTIONS.has(input.action))
    throw Error('invalid_cohort_gap_request');
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId),
    competencyId=G.id(input.competencyId),cohortId=G.id(input.cohortId);
  L.member(auth,inst,['admin']);
  const root=db.collection('institutions').doc(inst),id=S.key(inst,courseId,competencyId,cohortId,auth.uid);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    await Cohort.permission(tx,root,anc,auth,'approve');
    const skill=await Skill.record(tx,Skill.context(db,inst),competencyId,inst,courseId);
    if(!skill||skill.status!=='published'||!skill.lessonIds?.length)
      throw Error('competency_not_published');
    const guards=await Unit.readGuards(tx,root,anc,cohortId),
      rubricEpoch=await epochRead(tx,root,courseId,competencyId,cohortId);
    const ref=root.collection('academy_competency_cohort_gap_scans').doc(id),
      audit=root.collection('academy_competency_cohort_gap_audit');
    const snap=await tx.get(ref),old=snap.exists?
      S.validate(snap.data(),id,inst,courseId,competencyId,cohortId,auth.uid):null;
    if(old){
      const receipt=await tx.get(audit.doc(`${id}_r${old.revision}`));
      if(!receipt.exists||receipt.data()?.recordId!==id||
        receipt.data()?.revision!==old.revision||receipt.data()?.digest!==L.digest(old))
        throw Error('cohort_gap_scan_audit_failed');
    }
    const at=now().getTime();
    if(!Number.isSafeInteger(at)||at<1)throw Error('invalid_server_clock');
    const current=!!old&&at<old.expiresAt&&S.matches(old,guards,rubricEpoch,skill);
    if(input.action==='cohortGapStatus'||input.action==='cohortGapExport'){
      if(input.action==='cohortGapExport')return {csv:S.csv(old,current),
        scope:'completed_verified_cohort_aggregate_not_student_grades'};
      return {report:S.publicState(old,current),current,
        scope:'all_verified_active_admitted_unique_cohort_members_formative_only'};
    }
    const save=(row)=>{
      const entry={...row,updatedAt:serverTimestamp()};
      if(old)tx.set(ref,{...entry,createdAt:old.createdAt});
      else tx.create(ref,{...entry,createdAt:serverTimestamp()});
      tx.create(audit.doc(`${id}_r${row.revision}`),{recordId:id,revision:row.revision,
        digest:L.digest(row),action:input.action,actorUid:auth.uid,at:serverTimestamp()});
    };
    if(input.action==='cohortGapAuto'){
      if(!old||old.status!=='scanning'||typeof input.enabled!=='boolean')
        throw Error('cohort_gap_auto_invalid');
      L.revision(input.expectedRevision,old.revision);
      if(input.enabled&&!current)throw Error('cohort_gap_scan_stale_restart_required');
      const next={...old,revision:old.revision+1,backgroundEnabled:input.enabled,
        backgroundError:'',backgroundUpdatedAtUtc:new Date(at).toISOString()};
      save(next);return {report:S.publicState(next,current),current};
    }
    if(input.action==='cohortGapStart'){
      L.revision(input.expectedRevision,old?.revision||0);
      if(current&&old.status==='scanning')throw Error('cohort_gap_scan_already_current');
      const threshold=input.threshold??skill.passingScore;
      if(!Number.isSafeInteger(threshold)||threshold<1||threshold>100)
        throw Error('invalid_gap_threshold');
      const next={recordId:id,institutionId:inst,courseId,competencyId,cohortId,
        actorUid:auth.uid,status:'scanning',revision:(old?.revision||0)+1,
        threshold,competencyRevision:skill.revision,skillDigest:G.digest(skill),
        rubricEpoch,...guards,cursor:null,processed:0,eligible:0,
        excludedUnadmitted:0,assessed:0,criteria:S.empty(skill.rubric),pages:0,
        completedAtUtc:null,expiresAt:at+S.TTL_MS,
        backgroundEnabled:false,backgroundError:'',backgroundUpdatedAtUtc:null};
      save(next);return {report:S.publicState(next,true),current:true};
    }
    if(!old||!current)throw Error('cohort_gap_scan_stale_restart_required');
    if(old.status!=='scanning')throw Error('cohort_gap_scan_completed');
    L.revision(input.expectedRevision,old.revision);
    if(old.pages>=S.MAX_PAGES)throw Error('cohort_gap_scan_page_limit');
    let query=root.collection('academy_department_memberships')
      .where('cohortId','==',cohortId).where('active','==',true).orderBy('__name__');
    if(old.cursor)query=query.startAfter(old.cursor);
    const page=await tx.get(query.limit(2)),member=page.docs[0];
    let eligible=old.eligible,excluded=old.excludedUnadmitted;
    let totals={assessed:old.assessed,criteria:old.criteria};
    if(member){
      const m=member.data();
      if(!HEX.test(member.id)||!m||m.cohortId!==cohortId||m.active!==true||
        m.departmentId!==anc.department.recordId||
        member.id!==D.enrollmentKey(anc.department.recordId,cohortId,m.studentUid))
        throw Error('cohort_gap_membership_integrity_failed');
      let enrollment;
      try{enrollment=await Proof.employeeProof(tx,root,auth,anc,cohortId,m.studentUid,'approve');}
      catch(e){if(e.message==='program_admission_required')excluded++;else throw e;}
      if(enrollment){
        if(enrollment.enrollmentRecordId!==m.recordId)
          throw Error('cohort_gap_enrollment_binding_failed');
        eligible++;
        const approved=await latestApproved(tx,root,courseId,skill,cohortId,
          m.studentUid,enrollment.enrollmentRecordId);
        totals=S.apply(totals,approved,old.threshold);
      }
    }
    const processed=old.processed+(member?1:0),done=page.size<=1;
    if(processed>S.MAX_MEMBERS||processed>old.activeCount||
      (done&&processed!==old.activeCount))
      throw Error('cohort_gap_roster_counter_mismatch');
    const next={...old,revision:old.revision+1,processed,eligible,
      excludedUnadmitted:excluded,assessed:totals.assessed,criteria:totals.criteria,
      cursor:member?member.id:old.cursor,pages:old.pages+1,
      backgroundEnabled:done?false:old.backgroundEnabled===true,
      status:done?'completed':'scanning',
      completedAtUtc:done?new Date(at).toISOString():null};
    S.validate(next,id,inst,courseId,competencyId,cohortId,auth.uid);
    save(next);return {report:S.publicState(next,true),current:true};
  });
}
module.exports={run,epochRead,bumpRubricEpoch,latestApproved};
