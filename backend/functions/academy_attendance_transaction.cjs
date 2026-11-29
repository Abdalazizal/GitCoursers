'use strict';
/** Admin-SDK transaction boundary: exact approved calendar occurrence + full cohort roster. */
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const A=require('./academy_attendance_logic.cjs');

function collections(p){return {
  sheets:p.root.collection('academy_department_attendance'),
  audit:p.root.collection('academy_department_attendance_audit')};}
function active(rows,id,type){
  const found=rows.find(r=>r.recordId===id&&r.type===type);
  if(!found||found.current?.active!==true)throw new Error(`missing_approved_${type}`);
  return found;
}
function deptRows(rows,inst,dept){
  if(rows.some(r=>r.institutionId!==inst||r.departmentId!==dept))
    throw new Error('department_data_scope_mismatch');
  return rows;
}
async function verifiedContext(tx,p,rows,{sessionId,date,auth,entries,readRoster=true}){
  const session=active(rows,sessionId,'session');
  const cohort=active(rows,session.current.cohortId,'cohort');
  const term=active(rows,session.current.termId,'term');
  const staff=active(rows,session.current.staffId,'staff');
  if(session.current.termId!==cohort.current.termId||
    !['teacher','head'].includes(staff.current.role))throw new Error('invalid_session_dependencies');
  if(auth.token.role==='teacher'&&staff.current.userUid!==auth.uid)
    throw new Error('teacher_not_assigned_to_session');
  const live=rows.filter(r=>r.current?.active===true).map(r=>
    ({...r.current,recordId:r.recordId,type:r.type}));
  const events=D.calendar({from:date,to:date,terms:live.filter(r=>r.type==='term'),
    holidays:live.filter(r=>r.type==='holiday'),sessions:live.filter(r=>r.type==='session'),
    exceptions:live.filter(r=>r.type==='exception')});
  D.assertNoScheduleConflict(events);
  const occurrence=events.find(e=>e.sessionId===sessionId);
  if(!occurrence)throw new Error('session_not_scheduled_on_date');
  if(!readRoster)return {occurrence};
  const roster=rows.filter(r=>r.type==='enrollment'&&r.current?.active===true&&
    r.current.cohortId===cohort.recordId);
  if(roster.length<1||roster.length>50)throw new Error('attendance_roster_limit');
  const unique=new Set(roster.map(r=>r.current.studentUid));
  if(unique.size!==roster.length||entries.length!==unique.size||
    entries.some(e=>!unique.has(e.studentUid)))throw new Error('attendance_roster_mismatch');
  if(roster.some(r=>r.current.enrolledOn>(occurrence.originalDate||date)))
    throw new Error('attendance_predates_enrollment');
  // Verify every dependency and membership, not only its presence in a client-rendered list.
  const dependents=[session,cohort,term,staff,...roster];
  for(const r of dependents)await T.assertLatestAudit(tx,p,r);
  for(const r of roster){
    const membershipId=D.enrollmentKey(p.catalog.id,cohort.recordId,r.current.studentUid);
    const snap=await tx.get(p.memberships.doc(membershipId));
    const membership=snap.exists?snap.data():null;
    if(!membership||membership.departmentId!==p.catalog.id||
      membership.cohortId!==cohort.recordId||membership.studentUid!==r.current.studentUid||
      membership.recordId!==r.recordId||membership.active!==true)
      throw new Error('attendance_membership_integrity_failed');
  }
  const fingerprint=roster.map(r=>`${r.current.studentUid}:${r.recordId}:${r.revision}`)
    .sort().join('\n');
  return {occurrence,rosterDigest:A.sha(fingerprint)};
}
async function assertSheetAudit(tx,refs,row){
  if(!row)return;
  const snap=await tx.get(refs.audit.doc(`${row.recordId}_r${row.revision}`));
  if(!snap.exists||!D.auditMatches(row,snap.data()))
    throw new Error('attendance_audit_integrity_failed');
}
function checkSheet(row,inst,dept,id){
  if(row&&(row.recordId!==id||row.institutionId!==inst||row.departmentId!==dept))
    throw new Error('attendance_scope_mismatch');
}
async function save({db,auth,input,serverTimestamp,now}){
  D.assertActor(auth,input?.institutionId);
  const p=T.paths(db,input.institutionId,input.departmentId);
  const refs=collections(p);
  return db.runTransaction(async tx=>{
    await T.publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
    await T.accessFor(tx,p,auth,'schedule');
    const rows=deptRows(await T.departmentRows(tx,p),input.institutionId,input.departmentId);
    const skipContext=input.mode==='revoke';
    const ctx=skipContext?null:await verifiedContext(tx,p,rows,{sessionId:input.sessionId,
      date:input.date,auth,entries:A.entriesOf(input.entries)});
    const id=skipContext?D.assertId(input.recordId):A.attendanceId(input.departmentId,
      input.sessionId,ctx.occurrence.originalDate||ctx.occurrence.date);
    if(input.recordId&&input.recordId!==id)throw new Error('immutable_identity');
    const ref=refs.sheets.doc(id),snap=await tx.get(ref);
    const before=snap.exists?snap.data():null;
    checkSheet(before,input.institutionId,input.departmentId,id);
    await assertSheetAudit(tx,refs,before);
    if(skipContext&&(!before||before.sessionId!==input.sessionId||
      before.date!==input.date))throw new Error('immutable_identity');
    const next={...A.savePlan(auth,input,before),recordId:id};
    if(before&&before.date!==input.date)throw new Error('attendance_date_changed');
    if(!skipContext&&ctx.occurrence.date!==input.date)throw new Error('attendance_date_changed');
    tx.set(ref,{...next,updatedAt:serverTimestamp()});
    tx.create(refs.audit.doc(`${id}_r${next.revision}`),
      A.attendanceAudit('save',auth.uid,before,next,now()));
    return {recordId:id,revision:next.revision,status:next.workflowStatus,
      approvalRequired:true};
  });
}
async function decide({db,auth,input,serverTimestamp,now}){
  D.assertActor(auth,input?.institutionId,input?.action==='submit'?undefined:'admin');
  A.assertExact(input,['institutionId','departmentId','recordId','action','expectedRevision']);
  const p=T.paths(db,input.institutionId,input.departmentId,input.recordId);
  const refs=collections(p);
  return db.runTransaction(async tx=>{
    const ref=refs.sheets.doc(input.recordId),snap=await tx.get(ref);
    if(!snap.exists)throw new Error('not_found');
    const before=snap.data();
    checkSheet(before,input.institutionId,input.departmentId,input.recordId);
    await assertSheetAudit(tx,refs,before);
    await T.accessFor(tx,p,auth,input.action==='submit'?'schedule':'approve');
    let context=null;
    if(input.action==='approve'&&before.pending?.mode!=='revoke'){
      await T.publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
      const rows=deptRows(await T.departmentRows(tx,p),input.institutionId,input.departmentId);
      // A changed staff assignment invalidates a teacher's pending classroom sheet.
      const editorStaff=rows.find(r=>r.type==='staff'&&r.current?.active&&
        r.current.userUid===before.lastEditorUid&&r.recordId===
        rows.find(s=>s.recordId===before.sessionId)?.current?.staffId);
      if(before.lastEditorRole==='teacher'&&!editorStaff)
        throw new Error('attendance_teacher_assignment_changed');
      context=await verifiedContext(tx,p,rows,{sessionId:before.sessionId,
        date:before.date,auth:{...auth,token:{...auth.token,role:'admin'}},
        entries:before.pending.entries});
      const identity=A.attendanceId(input.departmentId,before.sessionId,
        context.occurrence.originalDate||context.occurrence.date);
      if(identity!==before.recordId)throw new Error('attendance_occurrence_changed');
    }
    const next=A.decisionPlan(auth,input,before,context);
    tx.set(ref,{...next,updatedAt:serverTimestamp()});
    tx.create(refs.audit.doc(`${next.recordId}_r${next.revision}`),
      A.attendanceAudit(input.action,auth.uid,before,next,now()));
    return {recordId:next.recordId,revision:next.revision,
      status:next.workflowStatus,approvalRequired:next.workflowStatus!=='approved'};
  });
}
module.exports={collections,verifiedContext,assertSheetAudit,save,decide};
