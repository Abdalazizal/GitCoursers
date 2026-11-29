'use strict';
const {txAll}=require('./tx_all.cjs');
/** All operational decisions run in Admin-SDK transactions. No client writes. */
const {createHash}=require('node:crypto');
const L=require('./academy_department_enterprise_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
function accessKey(dept,uid){return createHash('sha256').update(`${dept}\u0000${uid}`).digest('hex');}
function paths(db,institutionId,departmentId,recordId){
  L.assertInstitution(institutionId);L.assertId(departmentId);
  const root=db.collection('institutions').doc(institutionId);
  return {root,record:recordId?root.collection('academy_department_records').doc(L.assertId(recordId)):null,
    catalog:root.collection('academy_catalog').doc(departmentId),
    records:root.collection('academy_department_records'),
    audit:root.collection('academy_department_audit'),
    access:root.collection('academy_department_access'),
    memberships:root.collection('academy_department_memberships'),
    counters:root.collection('academy_department_cohort_counters')};
}
async function publishedDepartment(tx,catalog,institutionId,departmentId){
  const snap=await tx.get(catalog),row=snap.exists?snap.data():null;
  if(!row||row.institutionId!==institutionId||row.recordId!==departmentId||
    row.type!=='department'||row.status!=='published')throw new Error('department_not_published');
  return row;
}
async function accessFor(tx,p,auth,right){
  const snap=await tx.get(p.access.doc(accessKey(p.catalog.id||'',auth.uid)));
  // p.catalog.id is the department document id and cannot be set by clients.
  const grant=snap.exists?snap.data():null;
  L.assertAccess(auth,grant,p.catalog.id,right);
  return grant;
}
async function departmentRows(tx,p){
  const docs=await tx.get(p.records.where('departmentId','==',p.catalog.id).limit(301));
  if(docs.size>300)throw new Error('department_record_limit');
  return docs.docs.map(doc=>doc.data());
}
function active(row){return row?.current?.active===true?row.current:null;}
function findLive(rows,id,type){
  const row=rows.find(r=>r.recordId===id&&r.type===type);
  if(!active(row))throw new Error('missing_approved_'+type);
  return active(row);
}
function projected(rows,recordId,next){
  return [...rows.filter(r=>r.recordId!==recordId),next];
}
async function assertSpecialization(tx,p,id,department){
  const snap=await tx.get(p.root.collection('academy_catalog').doc(id));
  const row=snap.exists?snap.data():null;
  if(!row||row.type!=='discipline'||row.status!=='published'||
    row.institutionId!==department.institutionId||row.departmentId!==department.recordId||
    row.parentId!==department.parentId)throw new Error('specialization_not_published_in_department');
  const field=await tx.get(p.root.collection('academy_catalog').doc(department.parentId));
  if(!field.exists||field.data().status!=='published'||field.data().type!=='field'||
    field.data().institutionId!==department.institutionId)throw new Error('field_not_published');
}
async function assertTrack(tx,p,id,specializationId,department){
  const snap=await tx.get(p.root.collection('academy_catalog').doc(id));
  const row=snap.exists?snap.data():null;
  if(!row||row.type!=='track'||row.status!=='published'||
    row.institutionId!==department.institutionId||row.parentId!==specializationId)
    throw new Error('track_not_published_in_specialization');
}
function currentRows(rows){return rows.filter(r=>active(r)).map(r=>({
  ...active(r),recordId:r.recordId,type:r.type,departmentId:r.departmentId}));}
async function assertLatestAudit(tx,p,before){
  if(!before)return;
  if(!Number.isSafeInteger(before.revision)||before.revision<1||
    before.institutionId!==p.root.id||before.departmentId!==p.catalog.id)
    throw new Error('department_audit_integrity_failed');
  const snap=await tx.get(p.audit.doc(`${before.recordId}_r${before.revision}`));
  if(!snap.exists||!L.auditMatches(before,snap.data()))
    throw new Error('department_audit_integrity_failed');
}
function assertTerm(day,term){
  if(!L.inDateRange(day,term.startDate,term.endDate))throw new Error('date_outside_term');
}
function conflictInSchedule(rows){
  const live=currentRows(rows);
  const sessions=live.filter(r=>r.type==='session');
  const terms=new Map(live.filter(r=>r.type==='term').map(r=>[r.recordId,r]));
  for(let i=0;i<sessions.length;i++)for(let j=i+1;j<sessions.length;j++){
    const a=sessions[i],b=sessions[j];
    if(a.weekday!==b.weekday||a.startMinute>=b.endMinute||b.startMinute>=a.endMinute)continue;
    const ta=terms.get(a.termId),tb=terms.get(b.termId);
    if(!ta||!tb||ta.endDate<tb.startDate||tb.endDate<ta.startDate)continue;
    if(a.staffId===b.staffId||a.resourceId===b.resourceId||a.cohortId===b.cohortId)
      throw new Error('schedule_conflict');
  }
  // A one-day override must not create a new overlap with another session.
  const exceptions=live.filter(r=>r.type==='exception');
  const holidays=live.filter(r=>r.type==='holiday');
  for(const e of exceptions.filter(x=>x.action==='move')){
    const newDate=e.newDate||e.date;
    const occurring=L.calendar({from:newDate,to:newDate,
      terms:live.filter(r=>r.type==='term'),holidays,sessions,exceptions});
    L.assertNoScheduleConflict(occurring);
  }
}
async function assertDependencies(tx,p,rows,next,department,verifiedIdentity,counter){
  const payload=next.pending?.mode==='upsert'?next.pending.payload:null;
  if(!payload)return;
  const current=currentRows(rows);
  const related=(id,type)=>findLive(rows,id,type);
  if(next.type==='staff'||next.type==='enrollment'){
    L.assertIdentity(verifiedIdentity,payload.userUid||payload.studentUid,
      next.institutionId,next.type);
  }
  if((next.type==='plan'||next.type==='review')&&payload.ownerStaffId)
    related(payload.ownerStaffId,'staff');
  if(next.type==='plan'){
    const term=payload.termId?related(payload.termId,'term'):null;
    const cohort=payload.cohortId?related(payload.cohortId,'cohort'):null;
    if(cohort&&(!term||cohort.termId!==payload.termId))
      throw new Error('plan_cohort_term_mismatch');
    if(term&&(payload.startDate<term.startDate||payload.endDate>term.endDate))
      throw new Error('plan_outside_term');
  }
  if(next.type==='review'&&payload.planId)related(payload.planId,'plan');
  if(next.type==='term'){
    const previous=rows.find(r=>r.recordId===next.recordId)?.current;
    if(previous?.active&&current.some(r=>['cohort','holiday','session'].includes(r.type)&&
        r.termId===next.recordId)&&
      (payload.startDate!==previous.startDate||payload.endDate!==previous.endDate||
       payload.timeZone!==previous.timeZone))throw new Error('term_has_active_cohorts');
  }
  if(next.type==='staff'){
    const assigned=current.filter(r=>r.type==='session'&&r.staffId===next.recordId);
    const minutes=assigned.reduce((sum,r)=>sum+r.endMinute-r.startMinute,0);
    if(assigned.length&&(!['teacher','head'].includes(payload.role)||
      minutes>payload.weeklyCapacityHours*60))throw new Error('staff_has_active_sessions');
  }
  if(next.type==='resource'){
    const assigned=current.filter(r=>r.type==='session'&&r.resourceId===next.recordId);
    if(assigned.length&&!['classroom','lab','online'].includes(payload.kind))
      throw new Error('resource_has_active_sessions');
    for(const session of assigned){
      const snap=await tx.get(p.counters.doc(session.cohortId));
      if(payload.kind!=='online'&&snap.exists&&
        snap.data().activeEnrolled>payload.capacityStudents)
        throw new Error('resource_capacity_below_enrollment');
    }
  }
  if(next.type==='holiday'){
    const term=related(payload.termId,'term');assertTerm(payload.date,term);
    if(current.some(r=>r.type==='holiday'&&r.recordId!==next.recordId&&
        r.termId===payload.termId&&r.date===payload.date))throw new Error('duplicate_holiday');
    for(const exception of current.filter(r=>r.type==='exception'&&r.action==='move'&&
      (r.newDate||r.date)===payload.date)){
      const session=related(exception.sessionId,'session');
      if(session.termId===payload.termId)throw new Error('holiday_collides_reschedule');
    }
  }
  if(next.type==='cohort'){
    related(payload.termId,'term');
    await assertSpecialization(tx,p,payload.specializationId,department);
    if(payload.trackId)await assertTrack(tx,p,payload.trackId,payload.specializationId,department);
    const previous=rows.find(r=>r.recordId===next.recordId)?.current;
    if(previous?.active&&(payload.termId!==previous.termId||
      payload.specializationId!==previous.specializationId))
      throw new Error('cohort_links_immutable');
    if(previous?.active&&(payload.trackId||null)!==(previous.trackId||null)&&
      current.some(r=>r.cohortId===next.recordId&&
        ['enrollment','session'].includes(r.type)))
      throw new Error('cohort_track_has_active_dependents');
    if(counter&&counter.activeEnrolled>payload.capacityStudents)
      throw new Error('cohort_capacity_below_enrollment');
  }
  if(next.type==='enrollment'){
    const cohort=related(payload.cohortId,'cohort');
    const term=related(cohort.termId,'term');assertTerm(payload.enrolledOn,term);
    if(!counter||(!counter.isSameActiveMember&&
       counter.activeEnrolled>=cohort.capacityStudents))
      throw new Error('cohort_capacity_exceeded');
  }
  if(next.type==='session'){
    const term=related(payload.termId,'term'),cohort=related(payload.cohortId,'cohort');
    if(cohort.trackId&&payload.trackId&&cohort.trackId!==payload.trackId)
      throw new Error('session_track_mismatch');
    if(payload.trackId)await assertTrack(tx,p,payload.trackId,cohort.specializationId,department);
    const staff=related(payload.staffId,'staff'),resource=related(payload.resourceId,'resource');
    if(cohort.termId!==payload.termId||!['head','teacher'].includes(staff.role)||
      !['classroom','lab','online'].includes(resource.kind)||
      (resource.kind!=='online'&&counter?.activeEnrolled>resource.capacityStudents)||
      !counter||counter.activeEnrolled<1)throw new Error('unavailable_session_resources');
    if(!L.validDate(term.startDate))throw new Error('invalid_term');
    let hasDay=false;
    for(let day=term.startDate,n=0;n<7&&day<=term.endDate;n++){
      if(L.dayOfWeek(day)===payload.weekday)hasDay=true;
      day=new Date(Date.parse(`${day}T00:00:00Z`)+86400000).toISOString().slice(0,10);
    }
    if(!hasDay)throw new Error('weekday_outside_term');
    const staffMinutes=current.filter(r=>r.type==='session'&&r.staffId===payload.staffId&&
      r.recordId!==next.recordId).reduce((s,r)=>s+r.endMinute-r.startMinute,0);
    if(staffMinutes+payload.endMinute-payload.startMinute>staff.weeklyCapacityHours*60)
      throw new Error('staff_weekly_capacity_exceeded');
  }
  if(next.type==='exception'){
    const session=related(payload.sessionId,'session'),term=related(session.termId,'term');
    assertTerm(payload.date,term);
    if(L.dayOfWeek(payload.date)!==session.weekday)throw new Error('exception_not_session_day');
    if(current.some(r=>r.type==='exception'&&r.recordId!==next.recordId&&
      r.sessionId===payload.sessionId&&r.date===payload.date))throw new Error('duplicate_exception');
    if(payload.action==='move'){
      const destination=payload.newDate||payload.date;
      assertTerm(destination,term);
      if(current.some(r=>r.type==='holiday'&&r.termId===session.termId&&r.date===destination))
        throw new Error('holiday_move_forbidden');
      const resource=related(payload.resourceId||session.resourceId,'resource');
      const cohort=related(session.cohortId,'cohort');
      if(!['classroom','lab','online'].includes(resource.kind)||
        (resource.kind!=='online'&&counter?.activeEnrolled>resource.capacityStudents)||
        cohort.termId!==session.termId)throw new Error('unavailable_session_resources');
    }
  }
  if(['session','exception'].includes(next.type)){
    const after=projected(rows,next.recordId,{...next,current:{...payload,active:true}});
    conflictInSchedule(after);
  }
}
function dependentRows(rows,row){
  const id=row.recordId;
  return currentRows(rows).filter(r=>r.recordId!==id&&(
    (row.type==='staff'&&(['plan','review'].includes(r.type)&&r.ownerStaffId===id||
      r.type==='session'&&r.staffId===id))||
    (row.type==='resource'&&r.type==='session'&&r.resourceId===id)||
    (row.type==='plan'&&r.type==='review'&&r.planId===id)||
    (row.type==='term'&&['holiday','cohort','session','plan'].includes(r.type)&&r.termId===id)||
    (row.type==='cohort'&&['enrollment','session','plan'].includes(r.type)&&r.cohortId===id)||
    (row.type==='session'&&r.type==='exception'&&r.sessionId===id)));
}
// A programme-sourced draft must remain linked to the same live, audited
// admission at the FINAL departmental approval, not just at draft creation.
// It is intentionally revalidated even if someone edits its sourceReference.
async function assertLiveProgramRequest(tx,p,before,now){
  if(before.type!=='enrollment'||!before.recordId.startsWith('program_reg_'))
    return;
  const payload=before.pending?.payload;
  const match=/^program:([A-Za-z0-9_-]{1,120});request:([A-Za-z0-9_-]{1,128});r([1-9]\d*)$/
    .exec(payload?.sourceReference||'');
  if(!match||payload.studentUid!==match[2])throw new Error('cohort_request_integrity_failed');
  const [,programId,studentUid,requestedRevisionText]=match;
  const expectedId='program_reg_'+createHash('sha256').update(
    `${p.root.id}\0${programId}\0${payload.cohortId}\0${studentUid}`)
    .digest('hex').slice(0,48);
  if(before.recordId!==expectedId)throw new Error('cohort_request_integrity_failed');
  const requests=p.root.collection('academy_program_admissions').doc(programId);
  const [requestSnap,admissionSnap,programSnap]=await txAll([
    tx.get(requests.collection('cohort_requests').doc(studentUid)),
    tx.get(requests.collection('applications').doc(studentUid)),
    tx.get(p.root.collection('academy_catalog').doc(programId)),
  ]);
  const request=requestSnap.exists?requestSnap.data():null;
  const admission=admissionSnap.exists?admissionSnap.data():null;
  const program=programSnap.exists?programSnap.data():null;
  if(!request||request.institutionId!==p.root.id||request.programId!==programId||
      request.studentUid!==studentUid||request.cohortId!==payload.cohortId||
      request.status!=='staged'||request.departmentDraftId!==before.recordId||
      request.revision!==Number(requestedRevisionText)+1||
      !admission||admission.institutionId!==p.root.id||
      admission.programId!==programId||admission.studentUid!==studentUid||
      admission.status!=='admitted'||admission.revision!==request.admissionRevision)
    throw new Error('program_admission_required');
  const PL=require('./academy_program_admissions_logic.cjs');
  const C=require('./academy_program_cohort_requests.cjs');
  const [requestAudit,admissionAudit]=await txAll([
    tx.get(requests.collection('cohort_request_audit')
      .doc(`${studentUid}_r${request.revision}`)),
    tx.get(requests.collection('audit')
      .doc(`${studentUid}_r${admission.revision}`)),
  ]);
  if(!requestAudit.exists||requestAudit.data().digest!==C.digest(request)||
      !admissionAudit.exists||admissionAudit.data().digest!==PL.digest(admission))
    throw new Error('cohort_request_integrity_failed');
  if(!program||program.recordId!==programId||program.institutionId!==p.root.id||
      program.type!=='program'||program.status!=='published')
    throw new Error('program_not_published');
  const trackSnap=await tx.get(p.root.collection('academy_catalog')
    .doc(PL.assertId(program.parentId)));
  const track=trackSnap.exists?trackSnap.data():null;
  const specSnap=await tx.get(p.root.collection('academy_catalog')
    .doc(PL.assertId(track?.parentId)));
  const spec=specSnap.exists?specSnap.data():null;
  if(!track||track.type!=='track'||track.status!=='published'||
      track.institutionId!==p.root.id||track.recordId!==program.parentId||
      !spec||spec.type!=='discipline'||spec.status!=='published'||
      spec.institutionId!==p.root.id||spec.departmentId!==p.catalog.id||
      spec.recordId!==track.parentId)
    throw new Error('course_cohort_mismatch');
  await C.verifiedCohort(tx,{root:p.root,catalog:{id:programId}},{
    departmentId:p.catalog.id,disciplineId:spec.recordId,trackId:track.recordId,
  },payload.cohortId,new Date(now()).toISOString().slice(0,10));
}
async function save({db,auth,input,serverTimestamp,now,verifiedIdentity}){
  L.assertActor(auth,input?.institutionId);
  const p=paths(db,input.institutionId,input.departmentId,input.recordId);
  return db.runTransaction(async tx=>{
    await publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    const right=input.type==='enrollment'?'enroll':
      ['session','exception','term','holiday'].includes(input.type)?'schedule':'edit';
    await accessFor(tx,p,auth,right);
    const refSnap=await tx.get(p.record),before=refSnap.exists?refSnap.data():null;
    await assertLatestAudit(tx,p,before);
    if(!before){
      const rows=await departmentRows(tx,p);
      if(rows.length>=300)throw new Error('department_record_limit');
    }
    const next=L.planSave(auth,input,before);
    if(next.pending.mode==='upsert'&&['staff','enrollment'].includes(next.type))
      L.assertIdentity(verifiedIdentity,next.pending.payload.userUid||
        next.pending.payload.studentUid,input.institutionId,next.type);
    tx.set(p.record,{...next,updatedAt:serverTimestamp()});
    tx.create(p.audit.doc(`${next.recordId}_r${next.revision}`),
      L.auditEvent('save',auth.uid,before,next,now()));
    return {recordId:next.recordId,revision:next.revision,status:next.workflowStatus};
  });
}
/** Atomic multi-record draft authoring. No grouped item becomes approved;
 * every submitted draft still needs its own independent reviewer. */
async function batchSave({db,auth,input,identities={},serverTimestamp,now,batchId}){
  L.assertActor(auth,input?.institutionId);
  if(!input||Object.keys(input).some(k=>!['institutionId','departmentId','items','preview'].includes(k))||
    !Array.isArray(input.items)||input.items.length<1||input.items.length>12||
    typeof input.preview!=='boolean'||JSON.stringify(input).length>68000||
    typeof batchId!=='string'||!ID.test(batchId))throw new Error('invalid_batch');
  const p=paths(db,input.institutionId,input.departmentId);
  const ids=new Set();
  const forms=input.items.map(item=>{
    if(!item||typeof item!=='object'||Array.isArray(item)||
      Object.keys(item).some(k=>!['recordId','type','mode','payload','reason','expectedRevision'].includes(k)))
      throw new Error('invalid_batch');
    L.assertId(item.recordId);
    if(ids.has(item.recordId))throw new Error('duplicate_batch_record');
    ids.add(item.recordId);
    return {...item,institutionId:input.institutionId,departmentId:input.departmentId};
  });
  return db.runTransaction(async tx=>{
    await publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    const rights=new Set(forms.map(f=>f.type==='enrollment'?'enroll':
      ['session','exception','term','holiday'].includes(f.type)?'schedule':'edit'));
    for(const right of rights)await accessFor(tx,p,auth,right);
    const rows=await departmentRows(tx,p);
    const beforeById=new Map(rows.map(r=>[r.recordId,r]));
    for(const form of forms)await assertLatestAudit(tx,p,beforeById.get(form.recordId));
    if(rows.length+forms.filter(f=>!beforeById.has(f.recordId)).length>300)
      throw new Error('department_record_limit');
    const planned=forms.map(form=>{
      const before=beforeById.get(form.recordId)||null;
      const next=L.planSave(auth,form,before);
      if(next.pending.mode==='upsert'&&['staff','enrollment'].includes(next.type)){
        const uid=next.type==='staff'?next.pending.payload.userUid:next.pending.payload.studentUid;
        L.assertIdentity(identities[uid],uid,input.institutionId,next.type);
      }
      return {before,next};
    });
    if(!input.preview){
      for(const {before,next} of planned){
        tx.set(p.records.doc(next.recordId),{...next,updatedAt:serverTimestamp()});
        tx.create(p.audit.doc(`${next.recordId}_r${next.revision}`),{
          ...L.auditEvent('save',auth.uid,before,next,now()),batchId});
      }
    }
    return {batchId,preview:input.preview,approvalRequired:true,
      items:planned.map(({next})=>({recordId:next.recordId,type:next.type,
        revision:next.revision,status:next.workflowStatus}))};
  });
}
async function decide({db,auth,input,serverTimestamp,now,verifiedIdentity}){
  L.assertActor(auth,input?.institutionId);
  if(!input||Object.keys(input).some(k=>!['institutionId','departmentId','recordId',
    'expectedRevision','action'].includes(k)))throw new Error('invalid_decision');
  const p=paths(db,input.institutionId,input.departmentId,input.recordId);
  return db.runTransaction(async tx=>{
    const snap=await tx.get(p.record);if(!snap.exists)throw new Error('not_found');
    const before=snap.data();
    await assertLatestAudit(tx,p,before);
    if(before.institutionId!==input.institutionId||before.departmentId!==input.departmentId||
      before.recordId!==input.recordId)throw new Error('immutable_identity');
    const right=input.action==='submit'?
      (before.type==='enrollment'?'enroll':
      ['session','exception','term','holiday'].includes(before.type)?'schedule':'edit'):'approve';
    await accessFor(tx,p,auth,right);
    const next=L.planDecision(auth,{action:input.action,expectedRevision:input.expectedRevision},before);
    if(input.action==='approve'){
      await assertLiveProgramRequest(tx,p,before,now);
      const department=await publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
      const rows=await departmentRows(tx,p);
      const payload=next.current,mode=before.pending.mode;
      let counter=null, counterRef=null,membership=null,membershipRef=null;
      if(before.type==='enrollment'){
        const original=mode==='retire'?before.current:before.pending.payload;
        const cohortId=original.cohortId;
        counterRef=p.counters.doc(cohortId);
        const countSnap=await tx.get(counterRef);
        counter=countSnap.exists?countSnap.data():{activeEnrolled:0};
        membershipRef=p.memberships.doc(L.enrollmentKey(input.departmentId,cohortId,original.studentUid));
        const ms=await tx.get(membershipRef);
        membership=ms.exists?ms.data():null;
        if(!Number.isSafeInteger(counter.activeEnrolled)||counter.activeEnrolled<0)
          throw new Error('enrollment_counter_corrupt');
        if(mode==='upsert'&&membership?.active&&membership.recordId!==next.recordId)
          throw new Error('duplicate_active_enrollment');
        counter.isSameActiveMember=membership?.active===true&&membership.recordId===next.recordId;
      }
      if(before.type==='cohort'){
        const countSnap=await tx.get(p.counters.doc(next.recordId));
        counter=countSnap.exists?countSnap.data():{activeEnrolled:0};
      }
      if(before.type==='session'||before.type==='exception'){
        const cohortId=before.type==='session'?payload.cohortId:
          findLive(rows,payload.sessionId,'session').cohortId;
        const countSnap=await tx.get(p.counters.doc(cohortId));
        counter=countSnap.exists?countSnap.data():{activeEnrolled:0};
      }
      if(mode==='retire'){
        if(dependentRows(rows,before).length)throw new Error('active_operational_dependents');
        if(before.type==='exception')
          conflictInSchedule(projected(rows,before.recordId,next));
      } else await assertDependencies(tx,p,rows,{...next,pending:before.pending},
        department,verifiedIdentity,counter);
      if(before.type==='enrollment'){
        const enrollment=mode==='retire'?before.current:before.pending.payload;
        const nextCount=counter.activeEnrolled+(mode==='retire'?-1:
          membership?.active?0:1);
        if(nextCount<0)throw new Error('enrollment_counter_corrupt');
        // Protected unique membership and cohort counter change atomically.
        // Every enrollment approval/revocation invalidates in-progress cohort-rate scans.
        const enrollmentReportEpoch=counter.enrollmentReportEpoch??0;
        if(!Number.isSafeInteger(enrollmentReportEpoch)||enrollmentReportEpoch<0||
          enrollmentReportEpoch>=100000000)throw new Error('enrollment_epoch_integrity_failed');
        tx.set(counterRef,{departmentId:input.departmentId,cohortId:enrollment.cohortId,
          activeEnrolled:nextCount,enrollmentReportEpoch:enrollmentReportEpoch+1,
          updatedAt:serverTimestamp()});
        tx.set(membershipRef,{departmentId:input.departmentId,
          cohortId:enrollment.cohortId,studentUid:enrollment.studentUid,
          recordId:next.recordId,active:mode!=='retire',updatedAt:serverTimestamp()});
      }
      // A new session must never silently acquire more students than room capacity.
      if(before.type==='enrollment'&&mode==='upsert'){
        for(const session of currentRows(rows).filter(r=>r.type==='session'&&
          r.cohortId===before.pending.payload.cohortId)){
          const resource=findLive(rows,session.resourceId,'resource');
          if(resource.kind!=='online'&&counter.activeEnrolled+
             (counter.isSameActiveMember?0:1)>resource.capacityStudents)
            throw new Error('enrollment_exceeds_scheduled_room');
        }
      }
      if(before.type==='cohort'&&mode==='upsert'&&counter.activeEnrolled>next.current.capacityStudents)
        throw new Error('cohort_capacity_below_enrollment');
    }
    tx.set(p.record,{...next,updatedAt:serverTimestamp()});
    tx.create(p.audit.doc(`${next.recordId}_r${next.revision}`),
      L.auditEvent(input.action,auth.uid,before,next,now()));
    return {recordId:next.recordId,revision:next.revision,status:next.workflowStatus};
  });
}
async function grant({db,auth,input,target,serverTimestamp,now}){
  L.assertActor(auth,input?.institutionId,'admin');
  if(!input||Object.keys(input).some(k=>!['institutionId','departmentId','userUid',
    'rights','active','expectedRevision'].includes(k)))throw new Error('invalid_department_grant');
  const grantValue=L.validateGrant(input,target);
  const p=paths(db,input.institutionId,input.departmentId);
  return db.runTransaction(async tx=>{
    await publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    const grantId=accessKey(input.departmentId,input.userUid),ref=p.access.doc(grantId);
    const snap=await tx.get(ref),before=snap.exists?snap.data():null;
    if(!before){
      const grants=await tx.get(p.access.where('departmentId','==',input.departmentId).limit(301));
      if(grants.size>=300)throw new Error('department_access_limit');
    }
    const revision=(before?.revision||0)+1;
    if(input.expectedRevision!==revision-1)throw new Error('revision_conflict');
    if(before?.workflowStatus==='submitted')throw new Error('grant_under_review');
    const next={institutionId:input.institutionId,departmentId:input.departmentId,
      userUid:input.userUid,rights:before?.rights||[],active:before?.active===true,
      revision,workflowStatus:'submitted',lastEditorUid:auth.uid,
      lastReviewerUid:before?.lastReviewerUid||null,
      pending:{rights:grantValue.rights,active:grantValue.active}};
    tx.set(ref,{...next,updatedAt:serverTimestamp()});
    tx.create(p.audit.doc(`grant_${grantId}_r${revision}`),
      {schemaVersion:1,action:'grant_propose',actorUid:auth.uid,
        institutionId:input.institutionId,departmentId:input.departmentId,
        userUid:input.userUid,revision,proposedRights:grantValue.rights,
        proposedActive:grantValue.active,previousRights:next.rights,at:now()});
    return {userUid:input.userUid,revision,status:'submitted'};
  });
}
async function grantDecision({db,auth,input,target,serverTimestamp,now}){
  L.assertActor(auth,input?.institutionId,'admin');
  if(!input||Object.keys(input).some(k=>!['institutionId','departmentId','userUid',
    'action','expectedRevision'].includes(k))||
    !['approve','reject'].includes(input.action))throw new Error('invalid_grant_decision');
  const p=paths(db,input.institutionId,input.departmentId);
  L.assertUid(input.userUid);
  return db.runTransaction(async tx=>{
    await publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    const grantId=accessKey(input.departmentId,input.userUid),ref=p.access.doc(grantId);
    const snap=await tx.get(ref),before=snap.exists?snap.data():null;
    if(!before||before.institutionId!==input.institutionId||
      before.departmentId!==input.departmentId||before.userUid!==input.userUid)
      throw new Error('not_found');
    if(before.revision!==input.expectedRevision)throw new Error('revision_conflict');
    if(before.workflowStatus!=='submitted'||!before.pending)
      throw new Error('invalid_transition');
    if(before.lastEditorUid===auth.uid)throw new Error('separation_of_duties');
    if(input.action==='approve')L.validateGrant({institutionId:input.institutionId,
      departmentId:input.departmentId,userUid:input.userUid,
      rights:before.pending.rights,active:before.pending.active,expectedRevision:0},target);
    const revision=before.revision+1;
    const next={...before,revision,workflowStatus:input.action==='approve'?'approved':'rejected',
      rights:input.action==='approve'?before.pending.rights:before.rights,
      active:input.action==='approve'?before.pending.active:before.active,
      pending:null,lastReviewerUid:auth.uid};
    tx.set(ref,{...next,updatedAt:serverTimestamp()});
    tx.create(p.audit.doc(`grant_${grantId}_r${revision}`),
      {schemaVersion:1,action:`grant_${input.action}`,actorUid:auth.uid,
        institutionId:input.institutionId,departmentId:input.departmentId,
        userUid:input.userUid,revision,rights:next.rights,active:next.active,
        priorRights:before.rights,at:now()});
    return {userUid:input.userUid,revision,status:next.workflowStatus};
  });
}
module.exports={paths,accessKey,publishedDepartment,accessFor,departmentRows,
  save,batchSave,decide,grant,grantDecision,conflictInSchedule,assertDependencies,
  assertLatestAudit};
