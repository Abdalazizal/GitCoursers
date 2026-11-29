'use strict';
const {txAll}=require('./tx_all.cjs');
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const A=require('./academy_attendance_logic.cjs');
const S=require('./academy_attendance_transaction.cjs');
const db=getFirestore(),identity=getAuth();
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:60};
const serverTimestamp=()=>FieldValue.serverTimestamp();
const now=()=>new Date().toISOString();
function fail(error){
  if(error instanceof HttpsError)throw error;
  const reason=String(error?.message||error);
  if(['permission_denied','department_permission_denied','separation_of_duties',
    'teacher_not_assigned_to_session','attendance_teacher_assignment_changed'].includes(reason))
    throw new HttpsError('permission-denied',reason);
  if(reason==='revision_conflict')throw new HttpsError('aborted',reason);
  if(reason==='not_found')throw new HttpsError('not-found',reason);
  throw new HttpsError('failed-precondition',reason.startsWith('Firebase')?
    'Institutional service unavailable':reason);
}
async function actor(request,institutionId,admin=false){
  D.assertActor(request.auth,institutionId,admin?'admin':undefined);
  let account;try{account=await identity.getUser(request.auth.uid);}
  catch(_){throw new Error('permission_denied');}
  checkInstitutionSession(request.auth,account);
  if(account.disabled||!account.emailVerified||
    account.customClaims?.institutionId!==institutionId||
    account.customClaims?.role!==request.auth.token.role)
    throw new Error('permission_denied');
  return request.auth;
}
async function authorized(auth,input,right){
  const p=T.paths(db,input.institutionId,input.departmentId);
  const catalog=await p.catalog.get(),grant=await p.access.doc(
    T.accessKey(input.departmentId,auth.uid)).get();
  if(!catalog.exists||catalog.data().type!=='department'||
    catalog.data().status!=='published'||catalog.data().institutionId!==input.institutionId)
    throw new Error('department_not_published');
  D.assertAccess(auth,grant.exists?grant.data():null,input.departmentId,right);
  return p;
}
async function verifiedList(p,input){
  const refs=S.collections(p);
  const snap=await refs.sheets.where('departmentId','==',input.departmentId).limit(151).get();
  if(snap.size>150)throw new Error('attendance_page_limit');
  const rows=snap.docs.map(d=>d.data());
  if(rows.some(r=>r.institutionId!==input.institutionId||
    r.departmentId!==input.departmentId||r.recordId==null))
    throw new Error('attendance_scope_mismatch');
  await txAll(rows.map(async row=>{
    const evidence=await refs.audit.doc(`${row.recordId}_r${row.revision}`).get();
    if(!evidence.exists||!D.auditMatches(row,evidence.data()))
      throw new Error('attendance_audit_integrity_failed');
  }));
  return rows;
}
exports.academyDepartmentAttendancePrepare=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    A.assertExact(input,['institutionId','departmentId','sessionId','date']);
    const auth=await actor(request,input.institutionId);
    await authorized(auth,input,'schedule');
    return await db.runTransaction(async tx=>{
      const p=T.paths(db,input.institutionId,input.departmentId);
      await T.publishedDepartment(tx,p.catalog,input.institutionId,input.departmentId);
      await T.accessFor(tx,p,auth,'schedule');
      const rows=await T.departmentRows(tx,p);
      const session=rows.find(r=>r.recordId===D.assertId(input.sessionId)&&
        r.type==='session'&&r.current?.active===true);
      if(!session)throw new Error('missing_approved_session');
      const roster=rows.filter(r=>r.type==='enrollment'&&r.current?.active===true&&
        r.current.cohortId===session.current.cohortId);
      const entries=roster.map(r=>({studentUid:r.current.studentUid,status:'present'}));
      const context=await S.verifiedContext(tx,p,rows,{sessionId:input.sessionId,
        date:input.date,auth,entries});
      return {scope:'internal_approved_roster_not_external_SIS_attestation',
        recordId:A.attendanceId(input.departmentId,input.sessionId,
          context.occurrence.originalDate||context.occurrence.date),
        occurrence:context.occurrence,students:entries.map(e=>e.studentUid).sort(),
        rosterDigest:context.rosterDigest};
    });
  }catch(err){fail(err);}
});
exports.academyDepartmentAttendanceSave=onCall(OPTIONS,async request=>{
  try{const input=request.data||{},auth=await actor(request,input.institutionId);
    await authorized(auth,input,'schedule');
    return await S.save({db,auth,input,serverTimestamp,now});
  }catch(err){fail(err);}
});
exports.academyDepartmentAttendanceDecision=onCall(OPTIONS,async request=>{
  try{const input=request.data||{},admin=input.action!=='submit';
    const auth=await actor(request,input.institutionId,admin);
    await authorized(auth,input,admin?'approve':'schedule');
    return await S.decide({db,auth,input,serverTimestamp,now});
  }catch(err){fail(err);}
});
exports.academyDepartmentAttendanceList=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    A.assertExact(input,['institutionId','departmentId']);
    const auth=await actor(request,input.institutionId,true);
    const p=await authorized(auth,input,'approve');
    const rows=await verifiedList(p,input);
    return {scope:'admin_only_attendance_sheets',records:rows.sort((a,b)=>
      b.date.localeCompare(a.date)||a.recordId.localeCompare(b.recordId))};
  }catch(err){fail(err);}
});
exports.academyDepartmentAttendanceMySheets=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    A.assertExact(input,['institutionId','departmentId']);
    const auth=await actor(request,input.institutionId);
    const p=await authorized(auth,input,'schedule');
    // Return only the author's own sheets. Never disclose another teacher's roster.
    const sheets=await verifiedList(p,input);
    return {scope:'author_only_attendance_sheets',records:sheets.filter(r=>
      r.lastEditorUid===auth.uid).sort((a,b)=>b.date.localeCompare(a.date))};
  }catch(err){fail(err);}
});
exports.academyDepartmentAttendanceSummary=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    A.assertExact(input,['institutionId','departmentId']);
    const auth=await actor(request,input.institutionId,true);
    const p=await authorized(auth,input,'approve');
    const rows=await verifiedList(p,input);
    return {...A.approvedMetrics(rows),asOf:now(),recordsScanned:rows.length,
      officialAcademicGradeEvidence:false};
  }catch(err){fail(err);}
});
exports.academyDepartmentAttendanceCoverage=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    A.assertExact(input,['institutionId','departmentId','from','to']);
    const auth=await actor(request,input.institutionId,true);
    const p=await authorized(auth,input,'approve');
    const rowSnap=await p.records.where('departmentId','==',input.departmentId).limit(301).get();
    if(rowSnap.size>300)throw new Error('department_record_limit');
    const rows=rowSnap.docs.map(d=>d.data());
    if(rows.some(r=>r.institutionId!==input.institutionId||
      r.departmentId!==input.departmentId))throw new Error('department_data_scope_mismatch');
    const live=rows.filter(r=>r.current?.active===true).map(r=>
      ({...r.current,recordId:r.recordId,type:r.type}));
    const occurrences=D.calendar({from:input.from,to:input.to,
      terms:live.filter(r=>r.type==='term'),holidays:live.filter(r=>r.type==='holiday'),
      sessions:live.filter(r=>r.type==='session'),
      exceptions:live.filter(r=>r.type==='exception')});
    if(occurrences.length>100)throw new Error('attendance_coverage_window_too_large');
    D.assertNoScheduleConflict(occurrences);
    const refs=S.collections(p);
    const withIds=occurrences.map(e=>({...e,departmentId:input.departmentId}));
    const sheets=(await txAll(withIds.map(async e=>{
      const id=A.attendanceId(e.departmentId,e.sessionId,e.originalDate||e.date);
      const snap=await refs.sheets.doc(id).get();
      if(!snap.exists)return null;
      const row=snap.data(),audit=await refs.audit.doc(`${id}_r${row.revision}`).get();
      if(row.institutionId!==input.institutionId||row.departmentId!==input.departmentId||
        row.recordId!==id||!audit.exists||!D.auditMatches(row,audit.data()))
        throw new Error('attendance_audit_integrity_failed');
      return row;
    }))).filter(Boolean);
    return {...A.coverageReport(withIds,sheets),asOf:now()};
  }catch(err){fail(err);}
});
exports.academyDepartmentAttendanceAudit=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    A.assertExact(input,['institutionId','departmentId','recordId','afterRevision']);
    const auth=await actor(request,input.institutionId,true);
    const p=await authorized(auth,input,'approve');
    const refs=S.collections(p),id=D.assertId(input.recordId);
    const snap=await refs.sheets.doc(id).get();
    if(!snap.exists)throw new Error('not_found');
    const row=snap.data();
    if(row.institutionId!==input.institutionId||row.departmentId!==input.departmentId||
      row.recordId!==id)throw new Error('permission_denied');
    const after=input.afterRevision===undefined?0:A.revision(input.afterRevision);
    if(after>row.revision)throw new Error('invalid_cursor');
    const end=Math.min(row.revision,after+30);
    const events=await txAll(Array.from({length:end-after},(_,i)=>after+i+1)
      .map(async revision=>{
        const snap=await refs.audit.doc(`${id}_r${revision}`).get();
        return snap.exists?snap.data():null;
      }));
    const latest=await refs.audit.doc(`${id}_r${row.revision}`).get();
    return {recordId:id,events,missingEvents:events.filter(e=>!e).length,
      nextRevision:end<row.revision?end:null,
      latestIntegrity:latest.exists&&D.auditMatches(row,latest.data())?'verified':'mismatch'};
  }catch(err){fail(err);}
});
