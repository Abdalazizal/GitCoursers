'use strict';
const {txAll}=require('./tx_all.cjs');
/** Student-initiated cohort preferences. These are NOT memberships.
 * A manager may create an independently reviewable department draft, but
 * only the department approval endpoint can activate a membership. */
const {createHash}=require('node:crypto');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const L=require('./academy_program_admissions_logic.cjs');

const MAX_DEPARTMENT_ROWS=300;
function digest(row){
  const fields=['institutionId','programId','studentUid','cohortId',
    'admissionRevision','status','revision','requestedOn','lastActorUid',
    'lastReason','departmentDraftId'];
  return createHash('sha256').update(JSON.stringify(Object.fromEntries(
    fields.map(k=>[k,row[k]??null])))).digest('hex');
}
function refs(p){
  return {requests:p.admissions.collection('cohort_requests'),
    audit:p.admissions.collection('cohort_request_audit')};
}
async function getRequest(tx,p,uid){
  const r=refs(p),snap=await tx.get(r.requests.doc(uid));
  const row=snap.exists?snap.data():null;
  if(row){
    if(row.studentUid!==uid||row.programId!==p.catalog.id||
      row.institutionId!==p.root.id||!Number.isSafeInteger(row.revision)||
      row.revision<1||!['pending','cancelled','declined','staged'].includes(row.status))
      throw new Error('cohort_request_integrity_failed');
    const event=await tx.get(r.audit.doc(`${uid}_r${row.revision}`));
    if(!event.exists||event.data().digest!==digest(row)||
       event.data().revision!==row.revision)
      throw new Error('cohort_request_integrity_failed');
  }
  return row;
}
function visible(row){
  return row?{studentUid:row.studentUid,cohortId:row.cohortId,
    status:row.status,revision:row.revision,requestedOn:row.requestedOn,
    lastReason:row.lastReason,departmentDraftId:row.departmentDraftId||null}:null;
}
async function visibleWithDepartment(tx,p,row){
  const item=visible(row);
  if(!row||row.status!=='staged')return item;
  const snap=await tx.get(p.root.collection('academy_department_records')
    .doc(D.assertId(row.departmentDraftId)));
  const draft=snap.exists?snap.data():null;
  if(!draft||draft.recordId!==row.departmentDraftId||
      draft.institutionId!==p.root.id||draft.type!=='enrollment'||
      (draft.pending?.payload?.studentUid!==row.studentUid&&
       draft.current?.studentUid!==row.studentUid))
    throw new Error('registration_draft_integrity_failed');
  const audit=await tx.get(p.root.collection('academy_department_audit')
    .doc(`${draft.recordId}_r${draft.revision}`));
  if(!audit.exists||!D.auditMatches(draft,audit.data()))
    throw new Error('registration_draft_integrity_failed');
  return {...item,departmentStatus:draft.workflowStatus};
}
function updateRequest(tx,p,before,next,action,serverTimestamp){
  const r=refs(p),ref=r.requests.doc(next.studentUid);
  if(before)tx.set(ref,{...next,updatedAt:serverTimestamp()});
  else tx.create(ref,{...next,updatedAt:serverTimestamp()});
  tx.create(r.audit.doc(`${next.studentUid}_r${next.revision}`),{
    institutionId:p.root.id,programId:p.catalog.id,studentUid:next.studentUid,
    revision:next.revision,action,actorUid:next.lastActorUid,
    previousDigest:before?digest(before):null,digest:digest(next),
    at:serverTimestamp()});
}
async function verifiedCohort(tx,p,context,cohortId,day){
  const records=p.root.collection('academy_department_records');
  const snap=await tx.get(records.doc(D.assertId(cohortId)));
  const row=snap.exists?snap.data():null;
  if(!row||row.recordId!==cohortId||row.type!=='cohort'||
     row.institutionId!==p.root.id||
     row.departmentId!==context.departmentId||
     row.workflowStatus!=='approved'||row.current?.active!==true||
     row.current.specializationId!==context.disciplineId||
     row.current.trackId!==context.trackId)
    throw new Error('course_cohort_mismatch');
  const termId=D.assertId(row.current.termId);
  const [termSnap,cohortAudit,counterSnap]=await txAll([
    tx.get(records.doc(termId)),
    tx.get(p.root.collection('academy_department_audit')
      .doc(`${cohortId}_r${row.revision}`)),
    tx.get(p.root.collection('academy_department_cohort_counters').doc(cohortId)),
  ]);
  const term=termSnap.exists?termSnap.data():null;
  if(!term||term.recordId!==termId||term.type!=='term'||
      term.institutionId!==p.root.id||
      term.departmentId!==context.departmentId||
      term.workflowStatus!=='approved'||term.current?.active!==true||
      !D.validDate(term.current.startDate)||!D.validDate(term.current.endDate)||
      day>term.current.endDate)
    throw new Error('course_term_or_enrollment_invalid');
  const termAuditSnap=await tx.get(p.root.collection('academy_department_audit')
    .doc(`${termId}_r${term.revision}`));
  if(!cohortAudit.exists||!D.auditMatches(row,cohortAudit.data())||
      !termAuditSnap.exists||!D.auditMatches(term,termAuditSnap.data()))
    throw new Error('course_record_audit_failed');
  const counter=counterSnap.exists?counterSnap.data():{activeEnrolled:0};
  if(!Number.isSafeInteger(row.current.capacityStudents)||
      row.current.capacityStudents<1||
      !Number.isSafeInteger(counter.activeEnrolled)||counter.activeEnrolled<0||
      counterSnap.exists&&(counter.cohortId!==cohortId||
        counter.departmentId!==context.departmentId)||
      counter.activeEnrolled>row.current.capacityStudents)
    throw new Error('enrollment_counter_corrupt');
  if(typeof row.current.title!=='string'||!row.current.title.trim())
    throw new Error('course_cohort_mismatch');
  return {id:cohortId,title:row.current.title,
    cohortRevision:row.revision,termId,termEndDate:term.current.endDate,
    remainingSeats:row.current.capacityStudents-counter.activeEnrolled};
}
async function available({tx,p,context,day,input}){
  const all=await tx.get(p.root.collection('academy_department_records')
    .where('departmentId','==',context.departmentId).limit(MAX_DEPARTMENT_ROWS+1));
  if(all.size>MAX_DEPARTMENT_ROWS)throw new Error('department_record_limit');
  const matching=all.docs.filter(doc=>{
    const r=doc.data();
    return r.recordId===doc.id&&r.type==='cohort'&&
      r.current?.active===true&&r.workflowStatus==='approved'&&
      r.current.specializationId===context.disciplineId&&
      r.current.trackId===context.trackId;
  }).sort((a,b)=>a.id.localeCompare(b.id))
    .filter(doc=>!input.cursor||doc.id>input.cursor);
  const first=matching.slice(0,L.PAGE_SIZE+1),items=[];
  for(const doc of first.slice(0,L.PAGE_SIZE)){
    const option=await verifiedCohort(tx,p,context,doc.id,day);
    items.push({id:option.id,title:option.title,
      cohortRevision:option.cohortRevision,remainingSeats:option.remainingSeats,
      termEndDate:option.termEndDate,
      provenance:'approved_internal_department_cohort'});
  }
  return {items,nextCursor:first.length>L.PAGE_SIZE?first[L.PAGE_SIZE-1].id:null,
    readOnly:true};
}
async function act({db,p,auth,role,input,getUser,now,serverTimestamp,
  registrationContext,assertProgramManagerGrant,verifyLatestAudit,liveAncestry,page}){
  const action=input.action,uid=role==='student'?auth.uid:input.studentUid;
  if(action==='cohortMy')return db.runTransaction(async tx=>({
    request:await visibleWithDepartment(tx,p,
      await getRequest(tx,p,auth.uid))}));
  if(action==='cohortRequests')return db.runTransaction(async tx=>{
    await assertProgramManagerGrant(tx,p,auth,'view');
    return page(tx,refs(p).requests,input.cursor,async doc=>{
      const row=await getRequest(tx,p,doc.id);
      return visibleWithDepartment(tx,p,row);
    });
  });
  if(action==='cohortOptions')return db.runTransaction(async tx=>{
    const context=await registrationContext({tx,p,auth,role,input,getUser});
    return available({tx,p,context,day:L.todayUtc(now),input});
  });
  const day=L.todayUtc(now);
  return db.runTransaction(async tx=>{
    const previous=await getRequest(tx,p,uid);
    if(action==='cohortRequest'){
      const {expectedRevision:_ticketRevision,...admissionInput}=input;
      const context=await registrationContext({tx,p,auth,role,
        input:admissionInput,getUser});
      if(previous?.status==='pending'){
        if(previous.cohortId!==input.cohortId)
          throw new Error('cohort_request_already_active');
        return {status:'pending',revision:previous.revision,unchanged:true};
      }
      if(previous?.status==='staged')throw new Error('cohort_request_already_staged');
      if(previous&&previous.revision!==input.expectedRevision)
        throw new Error('revision_conflict');
      const option=await verifiedCohort(tx,p,context,input.cohortId,day);
      if(option.remainingSeats<1)throw new Error('cohort_capacity_exceeded');
      const next={institutionId:p.root.id,programId:p.catalog.id,
        studentUid:uid,cohortId:option.id,admissionRevision:context.row.revision,
        revision:(previous?.revision||0)+1,status:'pending',requestedOn:day,
        lastActorUid:uid,lastReason:null,departmentDraftId:null};
      updateRequest(tx,p,previous,next,action,serverTimestamp);
      return {status:'pending',revision:next.revision,unchanged:false};
    }
    if(previous&&previous.revision!==input.expectedRevision)
      throw new Error('revision_conflict');
    if(!previous||previous.status!=='pending')
      throw new Error('cohort_request_not_pending');
    if(action==='cohortCancel'||action==='cohortDecline'){
      if(action==='cohortDecline')
        await assertProgramManagerGrant(tx,p,auth,'approve');
      const next={...previous,status:action==='cohortCancel'?'cancelled':'declined',
        revision:previous.revision+1,lastActorUid:auth.uid,
        lastReason:action==='cohortDecline'?input.reason.trim():null};
      updateRequest(tx,p,previous,next,action,serverTimestamp);
      return {status:next.status,revision:next.revision,unchanged:false};
    }
    if(action!=='cohortStage')throw new Error('invalid_transition');
    await assertProgramManagerGrant(tx,p,auth,'approve');
    const context=await registrationContextForRequest();
    const grantSnap=await tx.get(p.root.collection('academy_department_access')
      .doc(T.accessKey(context.departmentId,auth.uid)));
    // Recheck both the programme admission and a distinct enroll grant.
    D.assertAccess(auth,grantSnap.exists?grantSnap.data():null,
      context.departmentId,'enroll');
    const student=await getUser(uid);
    D.assertIdentity(student,uid,p.root.id,'enrollment');
    const cohort=await verifiedCohort(tx,p,context,previous.cohortId,day);
    if(cohort.remainingSeats<1)throw new Error('cohort_capacity_exceeded');
    if(day>cohort.termEndDate)throw new Error('course_term_or_enrollment_invalid');
    const draftId='program_reg_'+createHash('sha256').update(
      `${p.root.id}\0${p.catalog.id}\0${previous.cohortId}\0${uid}`)
      .digest('hex').slice(0,48);
    const recordRef=p.root.collection('academy_department_records').doc(draftId);
    const existed=await tx.get(recordRef);
    if(existed.exists)throw new Error('registration_draft_already_exists');
    const recordDocs=await tx.get(p.root.collection('academy_department_records')
      .where('departmentId','==',context.departmentId).limit(MAX_DEPARTMENT_ROWS+1));
    if(recordDocs.size>=MAX_DEPARTMENT_ROWS)throw new Error('department_record_limit');
    const draft=D.planSave(auth,{institutionId:p.root.id,
      departmentId:context.departmentId,recordId:draftId,
      type:'enrollment',mode:'upsert',expectedRevision:0,
      payload:{studentUid:uid,cohortId:previous.cohortId,enrolledOn:day,
        sourceReference:`program:${p.catalog.id};request:${uid};r${previous.revision}`}},null);
    const next={...previous,revision:previous.revision+1,status:'staged',
      lastActorUid:auth.uid,lastReason:null,departmentDraftId:draftId};
    tx.create(recordRef,{...draft,updatedAt:serverTimestamp()});
    tx.create(p.root.collection('academy_department_audit')
      .doc(`${draftId}_r1`),D.auditEvent('save',auth.uid,null,draft,now().toISOString()));
    updateRequest(tx,p,previous,next,action,serverTimestamp);
    return {status:'staged',revision:next.revision,recordId:draftId,
      approvalRequired:true,unchanged:false};

    async function registrationContextForRequest(){
      const admissionSnap=await tx.get(p.applications.doc(uid));
      const admission=admissionSnap.exists?admissionSnap.data():null;
      await verifyLatestAudit(tx,p,admission);
      if(!admission||admission.status!=='admitted'||
          admission.revision!==previous.admissionRevision)
        throw new Error('program_admission_required');
      return registrationContext({tx,p,auth,role,input:{
        ...input,expectedRevision:admission.revision},getUser});
    }
  });
}
module.exports={act,digest,verifiedCohort};
