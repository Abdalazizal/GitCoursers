'use strict';
const W=require('./academy_week_control_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const G=require('./academy_unit_availability_logic.cjs');
const Prereq=require('./academy_unit_prerequisites.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Access=require('./academy_department_enterprise_transaction.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const {record:completionRecord}=require('./academy_lesson_completion_transaction.cjs');
function context(db,inst){const root=db.collection('institutions').doc(W.identifier(inst,W.INST));
  return {root,catalog:root.collection('academy_catalog'),weeks:root.collection('academy_course_weeks'),
    requests:root.collection('academy_week_change_requests'),audits:root.collection('academy_week_change_audit'),
    receipts:root.collection('academy_course_week_receipts')};}
function ensureRequest(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>12000)
    throw Error('invalid_week_request');
  W.identifier(input.institutionId,W.INST);W.identifier(input.courseId);
}
async function staff(tx,ctx,auth,anc,action){
  L.member(auth,ctx.root.id,['teacher','admin']);
  if(auth.token.role==='teacher'){
    if(action==='approve'||anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
  }else{
    const ref=ctx.root.collection('academy_department_access').doc(
      Access.accessKey(anc.department.recordId,auth.uid));
    const snap=await tx.get(ref);
    D.assertAccess(auth,snap.exists?snap.data():null,anc.department.recordId,
      action==='approve'?'approve':'view');
  }
}
async function verifyWeekReceipt(tx,ctx,row){
  const receipt=await tx.get(ctx.receipts.doc(`${row.recordId}_r${row.revision}`));
  const data=receipt.exists?receipt.data():null;
  if(!data||data.recordId!==row.recordId||data.revision!==row.revision||
    data.stateDigest!==row.stateDigest||data.actorUid!==row.lastReviewerUid)
    throw Error('week_receipt_integrity_failed');
}
async function allWeeks(tx,ctx,courseId){
  const page=await tx.get(ctx.weeks.where('courseId','==',courseId).limit(W.LIMIT+1));
  if(page.size>W.LIMIT)throw Error('week_count_limit');
  const rows=page.docs.map(doc=>W.checkWeek(doc.data(),courseId,ctx.root.id));
  if(rows.some(row=>row.recordId!==W.key(courseId,row.week.weekId)))
    throw Error('week_integrity_failed');
  for(const row of rows)await verifyWeekReceipt(tx,ctx,row);
  return rows;
}
async function readLessons(tx,ctx,course,week){
  const links=[];
  for(const id of week.lessonIds){
    const snap=await tx.get(ctx.catalog.doc(id)),row=snap.exists?snap.data():null;
    if(!row||row.type!=='lesson'||row.recordId!==id||row.institutionId!==ctx.root.id||
      row.parentId!==course.recordId||row.unitId!==week.unitId||
      !Number.isSafeInteger(row.revision)||row.revision<1||
      !['draft','submitted','published','rejected'].includes(row.status))
      throw Error('week_lesson_integrity_failed');
    links.push({id,revision:row.revision,unitId:row.unitId,status:row.status});
  }
  if(['published','scheduled'].includes(week.mode)&&
      !links.some(x=>x.status==='published'))throw Error('week_requires_published_lesson');
  return links;
}
async function propose({db,input,auth,serverTimestamp=()=>null}){
  ensureRequest(input);
  const ctx=context(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await staff(tx,ctx,auth,anc,'edit');
    if(input.expectedCourseRevision!==anc.course.revision)throw Error('revision_conflict');
    const week=W.canonical(input.week,anc.course),ref=ctx.weeks.doc(W.key(input.courseId,week.weekId));
    const snap=await tx.get(ref),existing=snap.exists?
      W.checkWeek(snap.data(),input.courseId,ctx.root.id):null;
    if(existing)await verifyWeekReceipt(tx,ctx,existing);
    if(input.expectedWeekRevision!==(existing?.revision||0))throw Error('revision_conflict');
    if(existing&&W.stamp(week)===existing.planDigest)throw Error('week_no_changes');
    const reason=input.reason?.trim();
    if(typeof reason!=='string'||reason.length<8||reason.length>600)
      throw Error('week_reason_required');
    const reqRef=ctx.requests.doc(),plan={institutionId:ctx.root.id,courseId:input.courseId,
      recordId:reqRef.id,weekId:week.weekId,week,planDigest:W.stamp(week),
      baseWeekRevision:existing?.revision||0,baseCourseRevision:anc.course.revision,
      requestedByUid:auth.uid,status:'submitted',reason,revision:1};
    plan.requestDigest=W.requestDigest(plan);
    tx.create(reqRef,{...plan,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    tx.create(ctx.audits.doc(),{action:'propose',requestId:reqRef.id,courseId:input.courseId,
      weekId:week.weekId,actorUid:auth.uid,digest:plan.planDigest,at:serverTimestamp()});
    return {requestId:reqRef.id,status:'submitted',revision:1};
  });
}
async function decide({db,input,auth,serverTimestamp=()=>null}){
  ensureRequest(input);W.identifier(input.requestId);
  if(!['approve','reject','cancel'].includes(input.action))throw Error('invalid_week_decision');
  if(input.action==='reject'&&(typeof input.decisionReason!=='string'||
    input.decisionReason.trim().length<8||input.decisionReason.length>600))
    throw Error('week_rejection_reason_required');
  const ctx=context(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const ref=ctx.requests.doc(input.requestId),snap=await tx.get(ref);
    const request=W.checkRequest(snap.exists?snap.data():null,ctx.root.id,
      input.courseId,input.requestId);
    if(request.status!=='submitted'||input.expectedRevision!==request.revision)
      throw Error('revision_conflict');
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    if(input.action==='cancel'){
      L.member(auth,ctx.root.id,['teacher','admin']);
      if(auth.uid!==request.requestedByUid)throw Error('permission_denied');
    }else{
      await staff(tx,ctx,auth,anc,'approve');
      if(auth.uid===request.requestedByUid)throw Error('separation_of_duties');
    }
    let row=null,weekRef=null,existing=null;
    if(input.action==='approve'){
      if(anc.course.revision!==request.baseCourseRevision)
        throw Error('week_course_revision_conflict');
      const week=W.canonical(request.week,anc.course);
      if(W.stamp(week)!==request.planDigest)throw Error('week_request_integrity_failed');
      weekRef=ctx.weeks.doc(W.key(input.courseId,week.weekId));
      const previous=await tx.get(weekRef);
      existing=previous.exists?W.checkWeek(previous.data(),input.courseId,ctx.root.id):null;
      if(existing)await verifyWeekReceipt(tx,ctx,existing);
      if((existing?.revision||0)!==request.baseWeekRevision)
        throw Error('week_revision_conflict');
      const rows=await allWeeks(tx,ctx,input.courseId);
      W.checkConflicts(week,rows,week.weekId);
      if(!existing&&rows.length>=W.LIMIT)throw Error('week_count_limit');
      const links=await readLessons(tx,ctx,anc.course,week);
      row={recordId:weekRef.id,institutionId:ctx.root.id,courseId:input.courseId,
        revision:(existing?.revision||0)+1,week,links,
        planDigest:W.stamp(week),sourceRequestId:request.recordId,
        lastReviewerUid:auth.uid,lastEditorUid:request.requestedByUid,
        courseRevision:anc.course.revision,updatedAt:serverTimestamp()};
      row.stateDigest=W.weekStateDigest(row);
    }
    const status=input.action==='approve'?'approved':input.action==='reject'?'rejected':'cancelled';
    tx.update(ref,{status,revision:2,decisionReason:input.action==='reject'?input.decisionReason.trim():'',
      reviewerUid:auth.uid,updatedAt:serverTimestamp()});
    if(row){if(existing)tx.set(weekRef,row);else tx.create(weekRef,row);
      tx.create(ctx.receipts.doc(`${row.recordId}_r${row.revision}`),{
        recordId:row.recordId,revision:row.revision,actorUid:auth.uid,
        stateDigest:row.stateDigest,sourceRequestId:request.recordId,at:serverTimestamp()});
    }
    tx.create(ctx.audits.doc(),{action:input.action,requestId:request.recordId,
      courseId:input.courseId,weekId:request.weekId,actorUid:auth.uid,
      digest:request.planDigest,at:serverTimestamp()});
    return {status,revision:2,weekRevision:row?.revision||null,
      note:'weekly_publication_controls_planner_only_unit_policy_controls_lessons'};
  });
}
async function list({db,input,auth}){
  ensureRequest(input);
  const ctx=context(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await staff(tx,ctx,auth,anc,'list');
    const rows=await allWeeks(tx,ctx,input.courseId);
    const reqs=await tx.get(ctx.requests.where('courseId','==',input.courseId).limit(41));
    if(reqs.size>40)throw Error('week_request_page_limit');
    const requests=reqs.docs.map(doc=>W.checkRequest(doc.data(),ctx.root.id,input.courseId,doc.id))
      .filter(row=>auth.token.role==='admin'||row.requestedByUid===auth.uid)
      .map(row=>({requestId:row.recordId,weekId:row.weekId,week:row.week,
        status:row.status,revision:row.revision,requestedByUid:row.requestedByUid,
        reason:row.reason,decisionReason:row.decisionReason||''}));
    return {courseId:input.courseId,courseRevision:anc.course.revision,
      units:anc.course.outline.map(x=>({id:x.id,title:x.title})),
      weeks:rows.map(W.publicWeek).sort((a,b)=>a.order-b.order),requests,
      truncatedRequests:reqs.size===40,scope:'authorized_institution_week_management'};
  });
}
async function checkedLessonCompletion(tx,ctx,auth,cohortId,enrollment,course,link){
  const id=H.entryId('lesson',course.recordId,link.id,cohortId,
    enrollment.enrollmentRecordId,auth.uid);
  const row=await completionRecord(tx,ctx.root.collection('academy_lesson_completions'),
    ctx.root.collection('academy_lesson_completion_audit'),id,ctx.root.id,'lesson');
  if(row&&(row.studentUid!==auth.uid||row.courseId!==course.recordId||
    row.lessonId!==link.id||row.cohortId!==cohortId||
    row.enrollmentRecordId!==enrollment.enrollmentRecordId))
    throw Error('week_completion_integrity_failed');
  return row?.status==='approved'&&row.lessonRevision===link.revision&&
    row.courseRevision===course.revision;
}
async function previousWeekApproved(tx,ctx,auth,cohortId,enrolled,anc,week){
  if(!week.requiresPreviousWeek)return true;
  const ref=ctx.weeks.doc(W.key(anc.course.recordId,week.previousWeekId)),snap=await tx.get(ref);
  const prior=W.checkWeek(snap.exists?snap.data():null,anc.course.recordId,ctx.root.id);
  await verifyWeekReceipt(tx,ctx,prior);
  if(prior.week.mode==='archived'||prior.week.order>=week.order||
    !prior.links.some(x=>x.status==='published'))throw Error('week_prerequisite_invalid');
  for(const link of prior.links){
    if(link.status!=='published')continue;
    const lessonSnap=await tx.get(ctx.catalog.doc(link.id)),lesson=lessonSnap.exists?lessonSnap.data():null;
    if(!lesson||lesson.recordId!==link.id||lesson.parentId!==anc.course.recordId||
      lesson.unitId!==prior.week.unitId||lesson.revision!==link.revision||
      lesson.status!=='published')throw Error('week_prerequisite_stale');
    if(!require('./academy_lesson_access_logic.cjs').isAvailable(lesson,anc.course))
      throw Error('week_prerequisite_lesson_not_available');
    if(!(await checkedLessonCompletion(tx,ctx,auth,cohortId,enrolled.proof,anc.course,link)))
      return false;
  }
  return true;
}
async function student({db,input,auth,now=()=>new Date()}){
  ensureRequest(input);
  const ctx=context(db,input.institutionId),cohortId=W.identifier(input.cohortId);
  L.member(auth,ctx.root.id,['student']);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    const enrolled=await T.learner(tx,{root:ctx.root},auth,anc,cohortId);
    const rows=await allWeeks(tx,ctx,input.courseId);
    const allowed=new Map(),available=[];
    for(const row of rows.sort((a,b)=>a.week.order-b.week.order)){
      if(!W.open(row,now()))continue;
      const unit=row.week.unitId;
      if(!G.isOpen(G.effectiveGate({unitId:unit},anc.course),now()))continue;
      if(!allowed.has(unit))allowed.set(unit,await Prereq.unitIsUnlocked(tx,
        ctx.root,anc.course,unit,auth.uid,cohortId,enrolled.proof));
      if(!allowed.get(unit))continue;
      available.push({weekId:row.week.weekId,unitId:unit,order:row.week.order,
        title:row.week.title,outcome:row.week.outcome,
        startOn:row.week.startOn,endOn:row.week.endOn,
        targetSeconds:row.week.targetSeconds,points:row.week.points,
        lessonCount:row.links.filter(x=>x.status==='published').length,
        requiresPreviousWeek:!!row.week.requiresPreviousWeek,
        previousWeekId:row.week.previousWeekId||''});
    }
    return {weeks:available,scope:'enrolled_visible_week_planner_only',
      note:'week_visibility_is_not_independent_lesson_authorization'};
  });
}
async function detail({db,input,auth,now=()=>new Date()}){
  ensureRequest(input);W.identifier(input.weekId);
  const ctx=context(db,input.institutionId),cohortId=W.identifier(input.cohortId);
  L.member(auth,ctx.root.id,['student']);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    const enrolled=await T.learner(tx,{root:ctx.root},auth,anc,cohortId);
    const snap=await tx.get(ctx.weeks.doc(W.key(input.courseId,input.weekId)));
    const row=W.checkWeek(snap.exists?snap.data():null,input.courseId,ctx.root.id);
    await verifyWeekReceipt(tx,ctx,row);
    if(!W.open(row,now())||!G.isOpen(G.effectiveGate({unitId:row.week.unitId},anc.course),now()))
      throw Error('week_not_available');
    if(!(await Prereq.unitIsUnlocked(tx,ctx.root,anc.course,row.week.unitId,
      auth.uid,cohortId,enrolled.proof)))throw Error('unit_prerequisite_required');
    if(!(await previousWeekApproved(tx,ctx,auth,cohortId,enrolled,anc,row.week)))
      throw Error('week_prerequisite_required');
    const lessons=[];let approved=0;
    for(const link of row.links){
      const lessonSnap=await tx.get(ctx.catalog.doc(link.id));
      const lesson=lessonSnap.exists?lessonSnap.data():null;
      if(!lesson||lesson.type!=='lesson'||lesson.recordId!==link.id||
        lesson.institutionId!==ctx.root.id||lesson.parentId!==input.courseId||
        lesson.unitId!==row.week.unitId||lesson.revision!==link.revision||
        lesson.status!==link.status)throw Error('week_links_need_review');
      if(link.status==='published'&&
        require('./academy_lesson_access_logic.cjs').isAvailable(lesson,anc.course,now())){
        const done=await checkedLessonCompletion(tx,ctx,auth,cohortId,enrolled.proof,anc.course,link);
        if(done)approved++;
        lessons.push({id:link.id,title:lesson.title,
          durationSeconds:lesson.durationSeconds,sequence:lesson.sequence,
          completion:done?'approved_internal_completion':'not_approved'});
      }
    }
    return {week:{...W.publicWeek(row),lessonIds:undefined},lessons,
      progress:{approvedLessons:approved,publishedLessons:lessons.length,
        percentage:lessons.length?Math.round(approved*10000/lessons.length)/100:0},
      scope:'enrolled_verified_internal_week_progress_not_official_results'};
  });
}
async function report({db,input,auth}){
  ensureRequest(input);W.identifier(input.weekId);
  const ctx=context(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await staff(tx,ctx,auth,anc,'list');
    const ref=ctx.weeks.doc(W.key(input.courseId,input.weekId)),snap=await tx.get(ref);
    const row=W.checkWeek(snap.exists?snap.data():null,input.courseId,ctx.root.id);
    await verifyWeekReceipt(tx,ctx,row);
    const lessons=[];let seconds=0,stale=0,published=0;
    for(const link of row.links){
      const result=await tx.get(ctx.catalog.doc(link.id)),lesson=result.exists?result.data():null;
      const current=!!lesson&&lesson.recordId===link.id&&lesson.type==='lesson'&&
        lesson.institutionId===ctx.root.id&&lesson.parentId===input.courseId&&
        lesson.unitId===row.week.unitId&&lesson.revision===link.revision&&
        lesson.status===link.status;
      if(!current){stale++;lessons.push({lessonId:link.id,state:'changed_since_approval'});continue;}
      seconds+=lesson.durationSeconds||0;
      if(lesson.status==='published')published++;
      lessons.push({lessonId:link.id,title:lesson.title,status:lesson.status,
        durationSeconds:lesson.durationSeconds});
    }
    return {week:W.publicWeek(row),lessons,statistics:{linked:row.links.length,
      published,stale,actualLessonSeconds:seconds,targetSeconds:row.week.targetSeconds,
      targetDifferenceSeconds:seconds-row.week.targetSeconds},
      scope:'staff_week_content_workload_not_student_completion_or_official_grades'};
  });
}
const csvCell=require('./safe_csv.cjs').cell;
async function portfolio({db,input,auth}){
  ensureRequest(input);
  if(input.format!==undefined&&!['summary','csv'].includes(input.format))
    throw Error('invalid_week_report_format');
  const ctx=context(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await staff(tx,ctx,auth,anc,'list');
    const rows=(await allWeeks(tx,ctx,input.courseId))
      .sort((a,b)=>a.week.order-b.week.order);
    const summary={totalWeeks:rows.length,activeWeeks:0,draft:0,published:0,
      hidden:0,scheduled:0,archived:0,totalTargetSeconds:0,totalPoints:0,
      linkedLessons:0,uniqueLinkedLessons:0,staleCourseRevision:0,
      byUnit:[]};
    const links=new Set(),groups=new Map(anc.course.outline.map(unit=>
      [unit.id,{unitId:unit.id,title:unit.title,weeks:0,
        targetSeconds:0,points:0,linkedLessons:0}]));
    for(const row of rows){
      const week=row.week;
      summary[week.mode]++;
      if(row.courseRevision!==anc.course.revision)summary.staleCourseRevision++;
      if(week.mode==='archived')continue;
      summary.activeWeeks++;
      summary.totalTargetSeconds+=week.targetSeconds;
      summary.totalPoints+=week.points;
      summary.linkedLessons+=week.lessonIds.length;
      const group=groups.get(week.unitId);
      if(!group)throw Error('week_unknown_unit');
      group.weeks++;group.targetSeconds+=week.targetSeconds;
      group.points+=week.points;group.linkedLessons+=week.lessonIds.length;
      for(const id of week.lessonIds)links.add(id);
    }
    summary.uniqueLinkedLessons=links.size;
    summary.byUnit=[...groups.values()];
    if(input.format!=='csv')return {summary,
      scope:'staff_audited_week_plan_metadata_not_live_student_outcomes',
      completeness:'all_approved_weeks_up_to_104'};
    const headers=['courseId','weekId','unitId','order','title','mode','startOn',
      'endOn','targetSeconds','points','requiresPreviousWeek','previousWeekId',
      'lessonIds','revision','courseRevision'];
    const lines=[headers.map(csvCell).join(',')];
    for(const row of rows){
      const week=row.week;
      const data=[row.courseId,week.weekId,week.unitId,week.order,week.title,
        week.mode,week.startOn,week.endOn,week.targetSeconds,week.points,
        week.requiresPreviousWeek,week.previousWeekId,
        week.lessonIds.join(';'),row.revision,row.courseRevision];
      lines.push(data.map(csvCell).join(','));
    }
    return {summary,csv:`\uFEFF${lines.join('\r\n')}`,
      exportedWeeks:rows.length,
      scope:'staff_audited_week_plan_export_not_official_results',
      completeness:'all_approved_weeks_up_to_104'};
  });
}
async function history({db,input,auth}){
  ensureRequest(input);W.identifier(input.weekId);
  const ctx=context(db,input.institutionId);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,ctx.root,ctx.root.id,input.courseId);
    await staff(tx,ctx,auth,anc,'list');
    const snap=await tx.get(ctx.audits.where('weekId','==',input.weekId).limit(41));
    if(snap.size>40)throw Error('week_audit_page_limit');
    const items=snap.docs.map(x=>x.data()).filter(x=>x.courseId===input.courseId)
      .map(x=>({action:x.action,requestId:x.requestId,actorUid:x.actorUid,
        weekId:x.weekId,at:x.at}));
    return {items,scope:'authorized_week_audit_events',isComplete:snap.size<40};
  });
}
module.exports={context,propose,decide,list,student,detail,report,portfolio,history,readLessons,allWeeks,previousWeekApproved,verifyWeekReceipt};
