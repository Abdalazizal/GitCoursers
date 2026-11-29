'use strict';
const {txAll}=require('./tx_all.cjs');
/** Only Admin SDK functions may create, approve or cancel program applications.
 * Counters, application revision and an immutable audit are one transaction. */
const L=require('./academy_program_admissions_logic.cjs');
const {assertPublishedParent}=require('./academy_workflow_logic.cjs');
const {verifyCourseEnrollment}=require('./academy_internal_course_link.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const W=require('./academy_program_week.cjs');
const C=require('./academy_program_cohort_requests.cjs');

function paths(db,institutionId,programId){
  const root=db.collection('institutions').doc(institutionId);
  const catalog=root.collection('academy_catalog').doc(programId);
  const admissions=root.collection('academy_program_admissions').doc(programId);
  return {root,catalog,admissions,
    applications:admissions.collection('applications'),
    audits:admissions.collection('audit')};
}
async function verifyLatestAudit(tx,p,row){
  if(!row)return;
  if(!Number.isSafeInteger(row.revision)||row.revision<1||
      row.institutionId!==p.root.id||row.programId!==p.catalog.id||
      !row.studentUid)
    throw new Error('program_application_integrity_failed');
  const snap=await tx.get(p.audits.doc(`${row.studentUid}_r${row.revision}`));
  if(!snap.exists||snap.data().digest!==L.digest(row)||
      snap.data().revision!==row.revision)
    throw new Error('program_application_integrity_failed');
}
async function liveAncestry(tx,p,program){
  if(!program.parentId)throw new Error('parent_not_published');
  const trackSnap=await tx.get(p.root.collection('academy_catalog').doc(L.assertId(program.parentId)));
  const track=trackSnap.exists?trackSnap.data():null;
  assertPublishedParent('program',track,p.root.id,program.parentId);
  const specializationSnap=await tx.get(p.root.collection('academy_catalog').doc(L.assertId(track.parentId)));
  const specialization=specializationSnap.exists?specializationSnap.data():null;
  assertPublishedParent('track',specialization,p.root.id,track.parentId);
  const fieldSnap=await tx.get(p.root.collection('academy_catalog').doc(L.assertId(specialization.parentId)));
  const field=fieldSnap.exists?fieldSnap.data():null;
  assertPublishedParent('discipline',field,p.root.id,specialization.parentId);
  if(specialization.departmentId){
    const departmentSnap=await tx.get(p.root.collection('academy_catalog')
      .doc(L.assertId(specialization.departmentId)));
    const department=departmentSnap.exists?departmentSnap.data():null;
    if(!department||department.type!=='department'||department.status!=='published'||
        department.recordId!==specialization.departmentId||
        department.institutionId!==p.root.id||department.parentId!==specialization.parentId)
      throw new Error('department_not_published');
  }
}
async function programFor(tx,p,day,phase){
  const snap=await tx.get(p.catalog);
  const program=L.assertOpenProgram(snap.exists?snap.data():null,p.root.id,p.catalog.id,day,phase);
  await liveAncestry(tx,p,program);
  return program;
}
async function page(tx,query,cursor,project,direction='asc'){
  let ordered=query.orderBy('__name__',direction);
  if(cursor)ordered=ordered.startAfter(cursor);
  const snap=await tx.get(ordered.limit(L.PAGE_SIZE+1));
  const docs=snap.docs.slice(0,L.PAGE_SIZE);
  const items=[];
  for(const doc of docs){const row=await project(doc);if(row)items.push(row);}
  return {items,nextCursor:snap.size>L.PAGE_SIZE?docs.at(-1).id:null};
}
// Existing V6.14 requests have only a YYYY-MM-DD request day. To avoid
// inventing intra-day timestamps, prioritise by UTC day, then UID as a stable
// tie-breaker. This is deterministic day-level priority, NOT strict intra-day FIFO.
async function oldestWaitlisted(tx,p){
  const snapshot=await tx.get(p.applications.where('status','==','waitlisted')
    .orderBy('requestedOn').limit(1));
  if(snapshot.docs.length===0)return null;
  const doc=snapshot.docs[0];
  const row=doc.data();
  if(row.status!=='waitlisted'||row.studentUid!==doc.id||
      row.programId!==p.catalog.id||row.institutionId!==p.root.id||
      typeof row.requestedOn!=='string'||
      !/^\d{4}-\d{2}-\d{2}$/.test(row.requestedOn))
    throw new Error('program_waitlist_integrity_failed');
  await verifyLatestAudit(tx,p,row);
  return row;
}
function messageId(revision){
  if(!Number.isSafeInteger(revision)||revision<1||revision>999999999999)
    throw new Error('program_revision_limit');
  return String(revision).padStart(12,'0');
}

// Every manager operation is scoped to an independently granted department.
// A broad institutional admin claim is insufficient to read applicants or
// change their decisions. A revoked grant blocks subsequent calls immediately.
async function assertProgramManagerGrant(tx,p,auth,right){
  const programSnap=await tx.get(p.catalog);
  const program=programSnap.exists?programSnap.data():null;
  if(!program||program.recordId!==p.catalog.id||
      program.institutionId!==p.root.id||program.type!=='program')
    throw new Error('program_not_found');
  const trackId=L.assertId(program.parentId);
  const trackSnap=await tx.get(p.root.collection('academy_catalog').doc(trackId));
  const track=trackSnap.exists?trackSnap.data():null;
  if(!track||track.recordId!==trackId||track.institutionId!==p.root.id||
      track.type!=='track')throw new Error('program_department_link_required');
  const specializationId=L.assertId(track.parentId);
  const specSnap=await tx.get(p.root.collection('academy_catalog').doc(specializationId));
  const spec=specSnap.exists?specSnap.data():null;
  if(!spec||spec.recordId!==specializationId||
      spec.institutionId!==p.root.id||spec.type!=='discipline'||
      !spec.departmentId)throw new Error('program_department_link_required');
  const departmentId=L.assertId(spec.departmentId);
  const grantSnap=await tx.get(p.root.collection('academy_department_access')
    .doc(T.accessKey(departmentId,auth.uid)));
  D.assertAccess(auth,grantSnap.exists?grantSnap.data():null,departmentId,right);
  return {program,track,specializationId,departmentId};
}

// A read-only context must check an admitted, audited programme application
// before querying even a single student membership. It is NOT an enrollment.
async function registrationContext({tx,p,auth,role,input,getUser}){
  if(role==='student'&&(input.studentUid!==undefined||
      input.expectedRevision!==undefined))throw new Error('permission_denied');
  if(role==='admin'&&(!input.studentUid||!input.expectedRevision))
    throw new Error('invalid_revision');
  const uid=role==='student'?auth.uid:input.studentUid;
  if(role==='admin')L.assertApplicant(await getUser(uid),uid,p.root.id);
  const admission=await tx.get(p.applications.doc(uid));
  const row=admission.exists?admission.data():null;
  if(row&&(row.studentUid!==uid||row.programId!==p.catalog.id||
      row.institutionId!==p.root.id))
    throw new Error('program_application_integrity_failed');
  await verifyLatestAudit(tx,p,row);
  if(!row||row.status!=='admitted')throw new Error('program_admission_required');
  if(role==='admin'&&row.revision!==input.expectedRevision)
    throw new Error('revision_conflict');
  const programSnap=await tx.get(p.catalog);
  const program=programSnap.exists?programSnap.data():null;
  if(!program||program.recordId!==p.catalog.id||
      program.institutionId!==p.root.id||program.type!=='program'||
      program.status!=='published')throw new Error('program_not_published');
  await liveAncestry(tx,p,program);
  const trackSnap=await tx.get(p.root.collection('academy_catalog')
    .doc(L.assertId(program.parentId)));
  const disciplineId=L.assertId(trackSnap.data()?.parentId);
  const specSnap=await tx.get(p.root.collection('academy_catalog').doc(disciplineId));
  const spec=specSnap.exists?specSnap.data():null;
  if(!spec?.departmentId)throw new Error('program_department_link_required');
  const departmentId=L.assertId(spec.departmentId);
  if(role==='admin'){
    const grantSnap=await tx.get(p.root.collection('academy_department_access')
      .doc(T.accessKey(departmentId,auth.uid)));
    D.assertAccess(auth,grantSnap.exists?grantSnap.data():null,departmentId,'approve');
  }
  return {uid,row,departmentId,disciplineId,trackId:program.parentId};
}

// A withdrawn or superseded internal enrollment is not a valid choice.
// Corrupted audits must FAIL CLOSED rather than silently disappear.
const STALE_COHORT_ERRORS=new Set(['active_course_enrollment_required',
  'course_cohort_mismatch','course_term_or_enrollment_invalid',
  'course_not_published','course_department_not_published']);
async function registrationCohorts({tx,p,auth,role,input,getUser}){
  const context=await registrationContext({tx,p,auth,role,input,getUser});
  const q=p.root.collection('academy_department_memberships')
    .where('studentUid','==',context.uid);
  return page(tx,q,input.cursor,async doc=>{
    const member=doc.data();
    if(member.studentUid!==context.uid||member.institutionId!==p.root.id||
        member.active!==true||member.departmentId!==context.departmentId)
      return null;
    const cohortId=D.assertId(member.cohortId);
    if(doc.id!==D.enrollmentKey(context.departmentId,cohortId,context.uid))
      throw new Error('course_membership_integrity_failed');
    let proof;
    try {
      proof=await verifyCourseEnrollment({tx,root:p.root,auth,
        institutionId:p.root.id,courseContext:{departmentId:context.departmentId,
          cohortId,trackId:context.trackId},disciplineId:context.disciplineId,
        studentUid:context.uid,right:role==='admin'?'approve':'self'});
    }catch(error){
      if(STALE_COHORT_ERRORS.has(error.message))return null;
      throw error;
    }
    const cohortSnap=await tx.get(p.root.collection('academy_department_records')
      .doc(cohortId));
    const title=cohortSnap.data()?.current?.title;
    if(typeof title!=='string'||!title.trim())
      throw new Error('course_cohort_mismatch');
    return {id:cohortId,title,cohortRevision:proof.cohortRevision,
      provenance:'approved_internal_department_enrollment'};
  });
}

async function runProgramAdmissions({db,auth,input,getUser,now,serverTimestamp}){
  L.assertRequest(input);
  if(!auth?.uid)throw new Error('permission_denied');
  const actor=await getUser(auth?.uid);
  L.assertActor(auth,actor,input);
  const {institutionId,programId,action}=input;
  const role=auth.token.role;
  const root=db.collection('institutions').doc(institutionId);
  if(action==='directory'){
    const directoryDay=L.todayUtc(now);
    return db.runTransaction(async tx=>page(tx,root.collection('academy_catalog')
      .where('type','==','program').where('status','==','published'),input.cursor,async doc=>{
        const row=doc.data();
        if(row.status!=='published'||row.institutionId!==institutionId||
            row.recordId!==doc.id)return null;
        const p=paths(db,institutionId,doc.id);
        try {await liveAncestry(tx,p,row);} catch(error) {
          if(['parent_not_published','department_not_published'].includes(error.message))
            return null;
          throw error;
        }
        const snapshot=await tx.get(p.admissions);
        const counts=L.counter(snapshot.exists?snapshot.data():null,doc.id,institutionId);
        if(row.seatCapacity!=null&&counts.admittedCount>row.seatCapacity)
          throw new Error('program_capacity_integrity_failed');
        return {id:doc.id,title:row.title,description:row.description||'',
          deliveryMode:row.deliveryMode,startDate:row.startDate,
          endDate:row.endDate,enrollmentDeadline:row.enrollmentDeadline||'',
          seatCapacity:row.seatCapacity,remainingSeats:row.seatCapacity==null?null:
            Math.max(0,row.seatCapacity-counts.admittedCount),
          enrollmentState:L.directoryState(row,counts,directoryDay)};
      }));
  }
  const p=paths(db,institutionId,programId);
  if(action==='my'){
    return db.runTransaction(async tx=>{
      const snap=await tx.get(p.applications.doc(auth.uid));
      const row=snap.exists?snap.data():null;
      await verifyLatestAudit(tx,p,row);
      return {application:row?{status:row.status,revision:row.revision,
        requestedOn:row.requestedOn,lastReason:row.lastReason}:null};
    });
  }
  if(action==='messages'){
    return db.runTransaction(async tx=>page(tx,
      p.applications.doc(auth.uid).collection('messages'),input.cursor,
      async doc=>{
        const row=doc.data();
        if(row.studentUid!==auth.uid||row.programId!==programId||
            row.institutionId!==institutionId||
            doc.id!==messageId(row.revision))
          throw new Error('program_message_integrity_failed');
        return {id:doc.id,status:row.status,revision:row.revision,
          action:row.action,reason:row.reason||null,read:row.readAt!=null};
      },'desc'));
  }
  if(action==='markRead'){
    return db.runTransaction(async tx=>{
      const ref=p.applications.doc(auth.uid).collection('messages')
        .doc(input.messageId);
      const snapshot=await tx.get(ref);
      const row=snapshot.exists?snapshot.data():null;
      if(!row||row.studentUid!==auth.uid||row.programId!==programId||
          row.institutionId!==institutionId||
          input.messageId!==messageId(row.revision))
        throw new Error('program_message_not_found');
      if(row.readAt!=null)return {read:true,unchanged:true};
      tx.update(ref,{readAt:serverTimestamp()});
      return {read:true,unchanged:false};
    });
  }
  if(action==='queue'){
    return db.runTransaction(async tx=>{
      await assertProgramManagerGrant(tx,p,auth,'view');
      const programSnap=await tx.get(p.catalog);
      const program=programSnap.exists?programSnap.data():null;
      const countsSnap=await tx.get(p.admissions);
      const counts=L.counter(countsSnap.exists?countsSnap.data():null,programId,institutionId);
      const first=await oldestWaitlisted(tx,p);
      const seats=Number.isSafeInteger(program?.seatCapacity)?
        Math.max(0,program.seatCapacity-counts.admittedCount):0;
      return {candidate:first?{studentUid:first.studentUid,
        expectedRevision:first.revision,requestedOn:first.requestedOn}:null,
        remainingSeats:seats,policy:'utc-day-then-uid'};
    });
  }
  if(['cohortOptions','cohortMy','cohortRequest','cohortCancel',
      'cohortRequests','cohortDecline','cohortStage'].includes(action)){
    return C.act({db,p,auth,role,input,getUser,now,serverTimestamp,
      registrationContext,assertProgramManagerGrant,verifyLatestAudit,
      liveAncestry,page});
  }
  if(action==='registrationCohorts'){
    return db.runTransaction(tx=>registrationCohorts({tx,p,auth,role,input,getUser}));
  }
  if(action==='cohortWeek'){
    return db.runTransaction(tx=>W.cohortWeek({tx,p,auth,role,input,getUser,
      registrationContext}));
  }
  if(action==='registrationStatus'){
    return db.runTransaction(async tx=>{
      const context=await registrationContext({tx,p,auth,role,input,getUser});
      const proof=await verifyCourseEnrollment({tx,root:p.root,auth,institutionId,
        courseContext:{departmentId:context.departmentId,
          cohortId:input.cohortId,trackId:context.trackId},
        disciplineId:context.disciplineId,studentUid:context.uid,
        right:role==='admin'?'approve':'self'});
      return {verified:true,programId,cohortId:input.cohortId,
        admissionRevision:context.row.revision,...proof,
        provenance:'approved_internal_department_enrollment',readOnly:true};
    });
  }
  if(action==='stats'){
    return db.runTransaction(async tx=>{
      if(role==='teacher'){
        const snap=await tx.get(p.catalog);
        const program=snap.exists?snap.data():null;
        if(!program||program.status!=='published'||
            program.institutionId!==institutionId||program.recordId!==programId||
            program.type!=='program')throw new Error('program_not_published');
        await liveAncestry(tx,p,program);
        const track=await tx.get(root.collection('academy_catalog')
          .doc(L.assertId(program.parentId)));
        const specialization=await tx.get(root.collection('academy_catalog')
          .doc(L.assertId(track.data().parentId)));
        const departmentId=specialization.data()?.departmentId;
        if(!departmentId)throw new Error('department_permission_denied');
        const grantSnap=await tx.get(root.collection('academy_department_access')
          .doc(T.accessKey(L.assertId(departmentId),auth.uid)));
        D.assertAccess(auth,grantSnap.exists?grantSnap.data():null,
          departmentId,'view');
      }
      if(role==='admin')await assertProgramManagerGrant(tx,p,auth,'view');
      const snap=await tx.get(p.admissions);
      const counts=L.counter(snap.exists?snap.data():null,programId,institutionId);
      return {active:counts.activeCount,admitted:counts.admittedCount,
        waitlisted:counts.waitlistedCount,pending:counts.activeCount-
          counts.admittedCount-counts.waitlistedCount};
    });
  }
  if(action==='roster'){
    return db.runTransaction(async tx=>{
      await assertProgramManagerGrant(tx,p,auth,'view');
      return page(tx,p.applications,input.cursor,async doc=>{
      const row=doc.data();
      if(row.institutionId!==institutionId||row.programId!==programId||
          row.studentUid!==doc.id)throw new Error('program_application_integrity_failed');
      await verifyLatestAudit(tx,p,row);
      return {studentUid:row.studentUid,status:row.status,revision:row.revision,
        requestedOn:row.requestedOn,lastReason:row.lastReason};
      });
    });
  }
  const studentUid=role==='student'?auth.uid:input.studentUid;
  if(['admit','promoteNext'].includes(action))
    L.assertApplicant(await getUser(studentUid),studentUid,institutionId);
  const day=L.todayUtc(now);
  return db.runTransaction(async tx=>{
    if(role==='admin')await assertProgramManagerGrant(tx,p,auth,'approve');
    const applicationRef=p.applications.doc(studentUid);
    const [applicationSnap,counterSnap]=await txAll([
      tx.get(applicationRef),tx.get(p.admissions)]);
    const previous=applicationSnap.exists?applicationSnap.data():null;
    if(previous&&(previous.studentUid!==studentUid||
      previous.programId!==programId||previous.institutionId!==institutionId))
      throw new Error('program_application_integrity_failed');
    await verifyLatestAudit(tx,p,previous);
    const existing=L.counter(counterSnap.exists?counterSnap.data():null,programId,institutionId);
    if(action==='apply'&&previous&&L.active(previous.status))
      return {status:previous.status,revision:previous.revision,unchanged:true};
    // A cancellation, rejection or revocation may proceed after a programme is
    // closed, so affected seats can always be released safely.
    let program;
    if(['apply','admit','promoteNext'].includes(action))
      program=await programFor(tx,p,day,action==='apply'?'apply':'admit');
    const capacity={...existing,seatCapacity:program?.seatCapacity??existing.seatCapacity??100000};
    // Every available seat goes to the oldest dated waitlisted application.
    // This check also applies to the older individual 'admit' API, so managers
    // cannot bypass the queue by calling the endpoint directly.
    if((action==='admit'||action==='promoteNext')&&
        existing.admittedCount<capacity.seatCapacity){
      const first=await oldestWaitlisted(tx,p);
      if(action==='promoteNext'&&(!first||first.studentUid!==studentUid))
        throw new Error('program_queue_changed');
      if(first&&first.studentUid!==studentUid)
        throw new Error('program_waitlist_priority_required');
    }
    const result=L.planTransition(action==='promoteNext'?'admit':action,
      previous,capacity,{actorUid:auth.uid,
      studentUid,reason:input.reason||'',today:day,expectedRevision:input.expectedRevision});
    if(result.unchanged)return {status:result.record.status,revision:result.record.revision,
      unchanged:true};
    const next=result.record;
    const {seatCapacity:_ignore,...newCounter}=result.capacity;
    const admissionReportEpoch=existing.admissionReportEpoch??0;
    if(!Number.isSafeInteger(admissionReportEpoch)||admissionReportEpoch<0||
      admissionReportEpoch>=100000000)throw new Error('admission_epoch_integrity_failed');
    newCounter.admissionReportEpoch=admissionReportEpoch+1;
    if(!applicationSnap.exists)tx.create(applicationRef,{...next,updatedAt:serverTimestamp()});
    else tx.set(applicationRef,{...next,updatedAt:serverTimestamp()});
    tx.set(p.admissions,{...newCounter,updatedAt:serverTimestamp()});
    tx.create(p.audits.doc(`${studentUid}_r${next.revision}`),{
      programId,institutionId,studentUid,revision:next.revision,
      status:next.status,actorUid:auth.uid,action,reason:next.lastReason,
      digest:L.digest(next),previousDigest:previous?L.digest(previous):null,
      at:serverTimestamp()});
    // In-app inbox, not external delivery. It is created atomically with the
    // verified application and audit; clients never write a notification.
    tx.create(applicationRef.collection('messages').doc(messageId(next.revision)),{
      institutionId,programId,studentUid,revision:next.revision,
      action,status:next.status,reason:next.lastReason,
      createdAt:serverTimestamp(),readAt:null,channel:'in_app',
    });
    return {status:next.status,revision:next.revision,unchanged:false};
  });
}
module.exports={runProgramAdmissions,verifyLatestAudit,liveAncestry,oldestWaitlisted};
