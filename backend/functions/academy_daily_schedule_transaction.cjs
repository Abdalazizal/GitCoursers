'use strict';
/** Governed weekly/day timetable: teacher draft -> separate admin approval.
 * A published planner is not a substitute for attendance or lesson access rights.
 */
const S=require('./academy_daily_schedule_logic.cjs');
const Xlsx=require('./academy_timetable_xlsx.cjs');
const W=require('./academy_week_control_logic.cjs');
const WT=require('./academy_week_control_transaction.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Access=require('./academy_department_enterprise_transaction.cjs');
const G=require('./academy_unit_availability_logic.cjs');
const Prereq=require('./academy_unit_prerequisites.cjs');
const Resources=require('./academy_schedule_resources.cjs');
const Official=require('./academy_schedule_official.cjs');
function ensureInput(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>61000)
    throw Error('invalid_daily_schedule_request');
  W.identifier(input.institutionId,W.INST);W.identifier(input.courseId);W.identifier(input.weekId);
}
function refs(db,inst){const root=db.collection('institutions').doc(inst);
  return {root,schedules:root.collection('academy_daily_schedules'),
    requests:root.collection('academy_daily_schedule_requests'),
    receipts:root.collection('academy_daily_schedule_receipts'),
    audits:root.collection('academy_daily_schedule_audit'),
    weeks:root.collection('academy_course_weeks')};
}
async function authorized(tx,ctx,auth,anc,operation){
  L.member(auth,ctx.root.id,['teacher','admin']);
  if(auth.token.role==='teacher'){
    if(operation==='approve'||anc.course.lastEditorUid!==auth.uid)
      throw Error('permission_denied');
    return;
  }
  const snap=await tx.get(ctx.root.collection('academy_department_access')
    .doc(Access.accessKey(anc.department.recordId,auth.uid)));
  D.assertAccess(auth,snap.exists?snap.data():null,anc.department.recordId,
    operation==='approve'?'approve':'view');
}
async function validWeek(tx,ctx,input){
  const snap=await tx.get(ctx.weeks.doc(W.key(input.courseId,input.weekId)));
  const row=W.checkWeek(snap.exists?snap.data():null,input.courseId,ctx.root.id);
  const receipt=await tx.get(ctx.root.collection('academy_course_week_receipts')
    .doc(`${row.recordId}_r${row.revision}`));
  const data=receipt.exists?receipt.data():null;
  if(!data||data.recordId!==row.recordId||data.revision!==row.revision||
    data.stateDigest!==row.stateDigest||data.actorUid!==row.lastReviewerUid)
    throw Error('week_receipt_integrity_failed');
  return row;
}
async function validSchedule(tx,ctx,input){
  const id=S.key(input.courseId,input.weekId);
  const snap=await tx.get(ctx.schedules.doc(id));
  if(!snap.exists)return null;
  const row=S.validateRow(snap.data(),ctx.root.id,input.courseId,input.weekId);
  const receipt=await tx.get(ctx.receipts.doc(`${id}_r${row.revision}`));
  const data=receipt.exists?receipt.data():null;
  if(!data||data.recordId!==id||data.revision!==row.revision||
    data.digest!==row.stateDigest||data.actorUid!==row.lastReviewerUid)
    throw Error('schedule_receipt_integrity_failed');
  return row;
}
async function publishedLessonCheck(tx,ctx,week,plan,input){
  if(plan.mode!=='published')return;
  const ids=new Set();
  for(const day of plan.days)if(day.enabled)
    for(const slot of day.slots)if(slot.visible&&slot.lessonId)ids.add(slot.lessonId);
  for(const exception of plan.exceptions)if(!exception.closed)
    for(const slot of exception.slots)if(slot.visible&&slot.lessonId)ids.add(slot.lessonId);
  for(const id of ids){
    const link=week.links.find(item=>item.id===id);
    if(!link||link.status!=='published')throw Error('schedule_lesson_not_published');
    const snap=await tx.get(ctx.root.collection('academy_catalog').doc(id));
    const lesson=snap.exists?snap.data():null;
    if(!lesson||lesson.type!=='lesson'||lesson.parentId!==input.courseId||
      lesson.unitId!==week.week.unitId||lesson.institutionId!==ctx.root.id||
      lesson.status!=='published'||lesson.revision!==link.revision)
      throw Error('schedule_lesson_changed');
  }
}
async function preview({db,input,auth}){
  ensureInput(input);const ctx=refs(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await authorized(tx,ctx,auth,anc,'edit');
    const week=await validWeek(tx,ctx,input);
    if(week.revision!==input.expectedWeekRevision||week.week.mode==='archived')
      throw Error('schedule_week_revision_conflict');
    const before=await validSchedule(tx,ctx,input);
    if((before?.revision||0)!==input.expectedScheduleRevision)
      throw Error('schedule_revision_conflict');
    const plan=S.canonical(input.plan,week.week);
    await publishedLessonCheck(tx,ctx,week,plan,input);
    await Resources.verifyBindings(tx,ctx.root,anc.department.recordId,plan);
    const oldWeek=before?.resourceWeekStartOn&&before?.resourceWeekEndOn
      ?{...week.week,startOn:before.resourceWeekStartOn,endOn:before.resourceWeekEndOn}
      :week.week;
    const official=await Official.check(tx,ctx.root,anc.department.recordId,
      plan,week.week,input.courseId,input.weekId);
    const claims=await Resources.reconcile(tx,ctx.root,before?.plan||null,plan,
      week.week,input.courseId,input.weekId,oldWeek);
    return {valid:true,counts:S.counts(plan),reservedResourceDays:claims.resourceDays,
      reservedOccurrences:claims.bookedOccurrences,officialSessionsChecked:official.officialSessions,
      weekRevision:week.revision,
      scheduleRevision:before?.revision||0,
      scope:'read_only_preflight_approval_rechecks_resource_conflicts_and_auth'};
  });
}
async function propose({db,input,auth,serverTimestamp=()=>null}){
  ensureInput(input);
  const ctx=refs(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await authorized(tx,ctx,auth,anc,'edit');
    const week=await validWeek(tx,ctx,input);
    if(week.week.mode==='archived')throw Error('schedule_week_archived');
    if(input.expectedWeekRevision!==week.revision)throw Error('week_revision_conflict');
    const before=await validSchedule(tx,ctx,input);
    if(input.expectedScheduleRevision!==(before?.revision||0))throw Error('schedule_revision_conflict');
    const plan=S.canonical(input.plan,week.week),digest=S.digest(plan);
    if(before&&before.planDigest===digest)throw Error('schedule_no_changes');
    const reason=input.reason?.trim();
    if(typeof reason!=='string'||reason.length<8||reason.length>600)
      throw Error('schedule_reason_required');
    const ref=ctx.requests.doc();
    const row={recordId:ref.id,institutionId:ctx.root.id,courseId:input.courseId,
      weekId:input.weekId,weekRevision:week.revision,baseRevision:before?.revision||0,
      requestedByUid:auth.uid,reason,plan,planDigest:digest,status:'submitted',revision:1};
    row.requestDigest=S.requestDigest(row);
    tx.create(ref,{...row,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    tx.create(ctx.audits.doc(),{action:'propose',courseId:input.courseId,
      weekId:input.weekId,requestId:ref.id,actorUid:auth.uid,digest,at:serverTimestamp()});
    return {requestId:ref.id,status:'submitted',revision:1,counts:S.counts(plan)};
  });
}
async function decide({db,input,auth,serverTimestamp=()=>null}){
  ensureInput(input);W.identifier(input.requestId);
  if(!['approve','reject','cancel'].includes(input.action))throw Error('schedule_decision_invalid');
  if(input.action==='reject'&&(typeof input.decisionReason!=='string'||
    input.decisionReason.trim().length<8||input.decisionReason.length>600))
    throw Error('schedule_rejection_reason_required');
  const ctx=refs(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const ref=ctx.requests.doc(input.requestId),snap=await tx.get(ref);
    const row=S.validateRequest(snap.exists?snap.data():null,ctx.root.id,
      input.courseId,input.requestId);
    if(row.weekId!==input.weekId||row.status!=='submitted'||
      row.revision!==input.expectedRevision)throw Error('schedule_revision_conflict');
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    if(input.action==='cancel'){
      L.member(auth,ctx.root.id,['teacher','admin']);
      if(auth.uid!==row.requestedByUid)throw Error('permission_denied');
    }else{
      await authorized(tx,ctx,auth,anc,'approve');
      if(auth.uid===row.requestedByUid)throw Error('separation_of_duties');
    }
    let updated=null,existing=null,claimChanges=[],claimedResourceDays=0;
    if(input.action==='approve'){
      const week=await validWeek(tx,ctx,input);
      if(week.revision!==row.weekRevision||week.week.mode==='archived')
        throw Error('schedule_week_revision_conflict');
      existing=await validSchedule(tx,ctx,input);
      if((existing?.revision||0)!==row.baseRevision)
        throw Error('schedule_revision_conflict');
      const plan=S.canonical(row.plan,week.week);
      if(S.digest(plan)!==row.planDigest)throw Error('schedule_request_integrity_failed');
      await publishedLessonCheck(tx,ctx,week,plan,input);
      await Resources.verifyBindings(tx,ctx.root,anc.department.recordId,plan);
      const existingWeek=existing?.resourceWeekStartOn&&existing?.resourceWeekEndOn
        ?{...week.week,startOn:existing.resourceWeekStartOn,endOn:existing.resourceWeekEndOn}
        :week.week;
      const official=await Official.check(tx,ctx.root,anc.department.recordId,
        plan,week.week,input.courseId,input.weekId);
      const claims=await Resources.reconcile(tx,ctx.root,existing?.plan||null,plan,
        week.week,input.courseId,input.weekId,existingWeek);
      claimChanges=claims.changes;claimedResourceDays=claims.resourceDays;
      updated={recordId:S.key(input.courseId,input.weekId),institutionId:ctx.root.id,
        courseId:input.courseId,weekId:input.weekId,weekRevision:week.revision,
        revision:(existing?.revision||0)+1,plan,planDigest:row.planDigest,
        resourceWeekStartOn:week.week.startOn,resourceWeekEndOn:week.week.endOn,
        sourceRequestId:row.recordId,lastReviewerUid:auth.uid,
        lastEditorUid:row.requestedByUid,updatedAt:serverTimestamp()};
      updated.stateDigest=S.receiptDigest(updated);
    }
    const status=input.action==='approve'?'approved':input.action==='reject'?'rejected':'cancelled';
    tx.update(ref,{status,revision:2,reviewerUid:auth.uid,
      decisionReason:input.action==='reject'?input.decisionReason.trim():'',
      updatedAt:serverTimestamp()});
    if(updated){Resources.write(tx,claimChanges);
      const target=ctx.schedules.doc(updated.recordId);
      if(existing)tx.set(target,updated);else tx.create(target,updated);
      tx.create(ctx.receipts.doc(`${updated.recordId}_r${updated.revision}`),{
        recordId:updated.recordId,revision:updated.revision,actorUid:auth.uid,
        digest:updated.stateDigest,sourceRequestId:row.recordId,at:serverTimestamp()});
    }
    tx.create(ctx.audits.doc(),{action:input.action,courseId:input.courseId,
      weekId:input.weekId,requestId:row.recordId,actorUid:auth.uid,
      digest:row.planDigest,at:serverTimestamp()});
    return {status,revision:2,scheduleRevision:updated?.revision??null,
      reservedResourceDays:updated?claimedResourceDays:0};
  });
}
async function list({db,input,auth}){
  ensureInput(input);const ctx=refs(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await authorized(tx,ctx,auth,anc,'view');
    const week=await validWeek(tx,ctx,input);
    const row=await validSchedule(tx,ctx,input);
    const reqs=await tx.get(ctx.requests.where('courseId','==',input.courseId).where('weekId','==',input.weekId).limit(51));
    if(reqs.size>50)throw Error('schedule_request_page_limit');
    const requests=reqs.docs.map(doc=>S.validateRequest(doc.data(),ctx.root.id,input.courseId,doc.id))
      .filter(x=>x.courseId===input.courseId&&(auth.token.role==='admin'||
        x.requestedByUid===auth.uid))
      .map(x=>({requestId:x.recordId,status:x.status,revision:x.revision,
        weekRevision:x.weekRevision,requestedByUid:x.requestedByUid,
        reason:x.reason,plan:x.plan,decisionReason:x.decisionReason||''}));
    return {weekRevision:week.revision,weekTitle:week.week.title,
      departmentId:anc.department.recordId,
      scheduleRevision:row?.revision||0,plan:row?.plan||null,
      needsReview:!!row&&row.weekRevision!==week.revision,
      counts:row?S.counts(row.plan):null,requests,
      scope:'approved_staff_week_daily_planner_not_attendance_or_grades'};
  });
}
async function student({db,input,auth,now=()=>new Date()}){
  ensureInput(input);W.identifier(input.cohortId);
  L.member(auth,input.institutionId,['student']);
  const ctx=refs(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    const enrolled=await T.learner(tx,{root:ctx.root},auth,anc,input.cohortId);
    const week=await validWeek(tx,ctx,input);
    if(!W.open(week,now())||!G.isOpen(G.effectiveGate({unitId:week.week.unitId},anc.course),now()))
      throw Error('schedule_week_not_open');
    if(!(await Prereq.unitIsUnlocked(tx,ctx.root,anc.course,week.week.unitId,
      auth.uid,input.cohortId,enrolled.proof)))throw Error('unit_prerequisite_required');
    if(!(await WT.previousWeekApproved(tx,WT.context(db,input.institutionId),auth,
      input.cohortId,enrolled,anc,week.week)))throw Error('week_prerequisite_required');
    const row=await validSchedule(tx,ctx,input);
    if(!row||row.plan.mode!=='published')return {plan:null,
      scope:'enrolled_only_no_published_daily_plan'};
    if(row.weekRevision!==week.revision)throw Error('schedule_week_changed');
    // Read-only reconciliation also prevents a stale official session from being
    // misrepresented in a student's planner after authorized changes upstream.
    await Official.check(tx,ctx.root,anc.department.recordId,row.plan,week.week,
      input.courseId,input.weekId);
    // Recheck linked current lesson status before releasing its identifier.
    const clean=S.studentPlan(row.plan);
    // One trusted catalog lookup per distinct week lesson, regardless of how
    // many parallel slots or date exceptions reuse it (max 24 unique links).
    const approvedLinks=new Map();
    for(const day of [...clean.days,...clean.exceptions])for(const slot of day.slots){
      if(!slot.lessonId)continue;
      if(!approvedLinks.has(slot.lessonId)){
        const linked=week.links.find(x=>x.id===slot.lessonId);
        if(!linked||linked.status!=='published')approvedLinks.set(slot.lessonId,false);
        else {
          const snap=await tx.get(ctx.root.collection('academy_catalog').doc(linked.id));
          const lesson=snap.exists?snap.data():null;
          approvedLinks.set(slot.lessonId,!!lesson&&lesson.type==='lesson'&&
            lesson.institutionId===ctx.root.id&&lesson.parentId===input.courseId&&
            lesson.unitId===week.week.unitId&&lesson.status==='published'&&
            lesson.revision===linked.revision&&
            require('./academy_lesson_access_logic.cjs')
              .isAvailable(lesson,anc.course,now()));
        }
      }
      if(!approvedLinks.get(slot.lessonId))slot._restricted=true;
    }
    // Remove stale or unpublished linked slots entirely, including the title.
    for(const day of [...clean.days,...clean.exceptions])
      day.slots=day.slots.filter(slot=>slot._restricted!==true);
    return {plan:clean,scheduleRevision:row.revision,weekRevision:week.revision,
      scope:'authorized_week_daily_planner_not_direct_lesson_or_attendance_access'};
  });
}
async function report({db,input,auth}){
  ensureInput(input);if(input.format!==undefined&&!['summary','csv','ics','xlsx'].includes(input.format))
    throw Error('schedule_format_invalid');
  const ctx=refs(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await authorized(tx,ctx,auth,anc,'view');
    const week=await validWeek(tx,ctx,input),row=await validSchedule(tx,ctx,input);
    if(!row)throw Error('schedule_not_found');
    if(row.weekRevision!==week.revision)throw Error('schedule_week_changed');
    return {statistics:S.counts(row.plan),scheduleRevision:row.revision,
      csv:input.format==='csv'?S.csv(row.plan,input.courseId,input.weekId):undefined,
      ics:input.format==='ics'?S.icsCalendar(row.plan,week.week,input.courseId,input.weekId):undefined,
      xlsxBase64:input.format==='xlsx'?Xlsx.workbook(row.plan,input.courseId,input.weekId).toString('base64'):undefined,
      scope:'staff_schedule_workload_only_not_student_attendance_or_grades'};
  });
}
async function history({db,input,auth}){
  ensureInput(input);const ctx=refs(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await authorized(tx,ctx,auth,anc,'view');
    const snap=await tx.get(ctx.audits.where('courseId','==',input.courseId).where('weekId','==',input.weekId).limit(51));
    if(snap.size>50)throw Error('schedule_audit_page_limit');
    return {items:snap.docs.map(doc=>doc.data()).filter(x=>x.courseId===input.courseId)
      .map(({action,actorUid,requestId,weekId,at})=>({action,actorUid,requestId,weekId,at})),
      scope:'authorized_daily_schedule_audit_events'};
  });
}
module.exports={refs,validWeek,validSchedule,authorized,publishedLessonCheck,preview,propose,decide,list,student,report,history};
