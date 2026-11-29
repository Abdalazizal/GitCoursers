'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {randomUUID}=require('node:crypto');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const L=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const E=require('./academy_external_provenance_transaction.cjs');
const R=require('./academy_department_reconciliation_logic.cjs');
const I=require('./academy_internal_results_logic.cjs');
const db=getFirestore(), authService=getAuth();
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:45};
const serverTimestamp=()=>FieldValue.serverTimestamp();
const now=()=>new Date().toISOString();
function fail(err){
  if(err instanceof HttpsError)throw err;
  const message=String(err?.message||err);
  if(['permission_denied','department_permission_denied','separation_of_duties',
    'unverified_department_identity'].includes(message))throw new HttpsError('permission-denied',message);
  if(message.includes('revision_conflict'))throw new HttpsError('aborted','revision_conflict');
  if(message==='not_found')throw new HttpsError('not-found',message);
  // Do not leak database internals, other students or auth-account details.
  throw new HttpsError('failed-precondition',
    message.startsWith('Firebase')?'Institutional service unavailable':message);
}
async function currentActor(request,institutionId,admin=false){
  const uid=L.assertActor(request.auth,institutionId,admin?'admin':undefined);
  let live;
  try{live=await authService.getUser(uid);}catch(_){throw new Error('permission_denied');}
  checkInstitutionSession(request.auth,live);
  if(live.disabled||!live.emailVerified||
    live.customClaims?.institutionId!==institutionId||
    live.customClaims?.role!==request.auth.token.role)throw new Error('permission_denied');
  return request.auth;
}
async function targetIdentity(type,payload){
  if(!['staff','enrollment'].includes(type)||!payload)return null;
  const uid=type==='staff'?payload.userUid:payload.studentUid;
  L.assertUid(uid);
  try{return await authService.getUser(uid);}catch(_){throw new Error('unverified_department_identity');}
}
async function currentGrant(p,actor,right){
  const department=await p.catalog.get();
  if(!department.exists||department.data().status!=='published'||
    department.data().type!=='department'||
    department.data().institutionId!==actor.token.institutionId)
    throw new Error('department_not_published');
  const snap=await p.access.doc(T.accessKey(p.catalog.id,actor.uid)).get();
  const grant=snap.exists?snap.data():null;
  L.assertAccess(actor,grant,p.catalog.id,right);
  return grant;
}
exports.academyDepartmentGrant=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await currentActor(request,input.institutionId,true);
    const target=await authService.getUser(L.assertUid(input.userUid));
    return await T.grant({db,auth,input,target,serverTimestamp,now});
  }catch(err){fail(err);}
});
exports.academyDepartmentGrantDecision=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await currentActor(request,input.institutionId,true);
    let target=null;
    if(input.action==='approve'){
      try{target=await authService.getUser(L.assertUid(input.userUid));}
      catch(_){throw new Error('unverified_department_identity');}
    }
    return await T.grantDecision({db,auth,input,target,serverTimestamp,now});
  }catch(err){fail(err);}
});
exports.academyDepartmentSave=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await currentActor(request,input.institutionId);
    const p=T.paths(db,input.institutionId,input.departmentId,input.recordId);
    const right=input.type==='enrollment'?'enroll':
      ['session','exception','term','holiday'].includes(input.type)?'schedule':'edit';
    // Resolve student/staff identity only after a current department grant passes.
    await currentGrant(p,auth,right);
    const verifiedIdentity=await targetIdentity(input.type,input.mode==='upsert'?input.payload:null);
    return await T.save({db,auth,input,serverTimestamp,now,verifiedIdentity});
  }catch(err){fail(err);}
});
exports.academyDepartmentBatchSave=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await currentActor(request,input.institutionId);
    if(!Array.isArray(input.items)||input.items.length<1||input.items.length>12)
      throw new Error('invalid_batch');
    const p=T.paths(db,input.institutionId,input.departmentId);
    const rights=new Set(input.items.map(i=>i?.type==='enrollment'?'enroll':
      ['session','exception','term','holiday'].includes(i?.type)?'schedule':'edit'));
    for(const right of rights)await currentGrant(p,auth,right);
    const requested=input.items.filter(i=>i?.mode==='upsert'&&
      ['staff','enrollment'].includes(i?.type));
    const unique=new Set(requested.map(i=>i.type==='staff'?i.payload?.userUid:i.payload?.studentUid));
    const identities=Object.create(null);
    await Promise.all([...unique].map(async uid=>{
      L.assertUid(uid);
      try{identities[uid]=await authService.getUser(uid);}
      catch(_){throw new Error('unverified_department_identity');}
    }));
    return await T.batchSave({db,auth,input,identities,serverTimestamp,now,
      batchId:`batch_${randomUUID()}`});
  }catch(err){fail(err);}
});
exports.academyDepartmentDecision=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await currentActor(request,input.institutionId,input.action!=='submit');
    let verifiedIdentity=null;
    if(input.action==='approve'){
      const p=T.paths(db,input.institutionId,input.departmentId,input.recordId);
      await currentGrant(p,auth,'approve');
      const snap=await p.record.get();
      if(!snap.exists)throw new Error('not_found');
      const row=snap.data();
      if(row.type==='staff'||row.type==='enrollment'){
        const payload=row.pending?.mode==='upsert'?row.pending.payload:null;
        verifiedIdentity=await targetIdentity(row.type,payload);
      }
    }
    return await T.decide({db,auth,input,serverTimestamp,now,verifiedIdentity});
  }catch(err){fail(err);}
});
exports.academyDepartmentList=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId','afterId'].includes(k)))
      throw new Error('invalid_argument');
    const actor=await currentActor(request,input.institutionId);
    const p=T.paths(db,input.institutionId,input.departmentId);
    await currentGrant(p,actor,'view');
    const snap=await p.records.where('departmentId','==',input.departmentId).limit(301).get();
    if(snap.size>300)throw new Error('department_record_limit');
    const filtered=snap.docs.map(doc=>doc.data()).filter(row=>
      row.institutionId===input.institutionId&&row.departmentId===input.departmentId)
      .sort((a,b)=>a.recordId.localeCompare(b.recordId));
    const after=input.afterId||'';
    if(after&&(!/^[A-Za-z0-9_-]{1,120}$/.test(after)))throw new Error('invalid_cursor');
    const visible=filtered.filter(row=>row.recordId>after&&
      (row.type!=='enrollment'||actor.token.role==='admin'));
    // Student identities are not returned to instructors by the general list.
    return {records:visible.slice(0,60),nextCursor:visible.length>60?
      visible[59].recordId:null,scope:'institution_server_authoring'};
  }catch(err){fail(err);}
});
exports.academyDepartmentAccess=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_argument');
    const actor=await currentActor(request,input.institutionId);
    const p=T.paths(db,input.institutionId,input.departmentId);
    const grant=await currentGrant(p,actor,'view');
    return {departmentId:input.departmentId,rights:grant.rights,
      active:grant.active,scope:'institution_department_rights'};
  }catch(err){fail(err);}
});
exports.academyDepartmentGrantList=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_argument');
    await currentActor(request,input.institutionId,true);
    const p=T.paths(db,input.institutionId,input.departmentId);
    const department=await p.catalog.get();
    if(!department.exists||department.data().status!=='published'||
      department.data().type!=='department'||
      department.data().institutionId!==input.institutionId)
      throw new Error('department_not_published');
    const snap=await p.access.where('departmentId','==',input.departmentId).limit(301).get();
    if(snap.size>300)throw new Error('department_access_limit');
    return {grants:snap.docs.map(d=>d.data()).filter(g=>
      g.institutionId===input.institutionId&&g.departmentId===input.departmentId)
      .map(g=>({userUid:g.userUid,rights:g.rights,active:g.active,
        revision:g.revision,workflowStatus:g.workflowStatus,
        pending:g.pending,lastEditorUid:g.lastEditorUid,lastReviewerUid:g.lastReviewerUid}))};
  }catch(err){fail(err);}
});
exports.academyDepartmentAudit=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId','recordId','afterRevision'].includes(k)))
      throw new Error('invalid_argument');
    const actor=await currentActor(request,input.institutionId,true);
    const p=T.paths(db,input.institutionId,input.departmentId,input.recordId);
    await currentGrant(p,actor,'approve');
    const snap=await p.record.get();
    if(!snap.exists)throw new Error('not_found');
    const record=snap.data();
    if(record.institutionId!==input.institutionId||record.departmentId!==input.departmentId||
      record.recordId!==input.recordId)throw new Error('permission_denied');
    const after=input.afterRevision===undefined?0:input.afterRevision;
    if(!Number.isSafeInteger(after)||after<0||after>record.revision)
      throw new Error('invalid_cursor');
    const end=Math.min(record.revision,after+50);
    const events=await Promise.all(Array.from({length:end-after},(_,i)=>after+i+1)
      .map(async revision=>{
        const row=await p.audit.doc(`${record.recordId}_r${revision}`).get();
        return row.exists?row.data():null;
      }));
    return {recordId:record.recordId,history:events,missingEvents:events.filter(e=>!e).length,
      nextRevision:end<record.revision?end:null,
      latestIntegrity:end===record.revision?
        L.auditMatches(record,events.at(-1))?'verified':'mismatch':'not_in_page'};
  }catch(err){fail(err);}
});
exports.academyDepartmentRoster=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId','cohortId'].includes(k)))
      throw new Error('invalid_argument');
    const actor=await currentActor(request,input.institutionId,true);
    const p=T.paths(db,input.institutionId,input.departmentId);
    L.assertId(input.cohortId);
    await currentGrant(p,actor,'view');
    const snap=await p.records.where('departmentId','==',input.departmentId).limit(301).get();
    if(snap.size>300)throw new Error('department_record_limit');
    const rows=snap.docs.map(doc=>doc.data()).filter(r=>r.institutionId===input.institutionId&&
      r.departmentId===input.departmentId&&r.current?.active===true);
    const cohort=rows.find(r=>r.recordId===input.cohortId&&r.type==='cohort');
    if(!cohort)throw new Error('missing_approved_cohort');
    const students=rows.filter(r=>r.type==='enrollment'&&
      r.current.cohortId===input.cohortId);
    const sourceManifest=process.env.SHCA_EXTERNAL_TRUST_MANIFEST?
      P.readManifest(process.env.SHCA_EXTERNAL_TRUST_MANIFEST):[];
    const bindings=await E.collect({db,institutionId:input.institutionId,
      departmentId:input.departmentId,manifest:sourceManifest,rows:students});
    const correlated=students.map(r=>({
      enrollmentId:r.recordId,studentUid:r.current.studentUid,
      enrolledOn:r.current.enrolledOn,sourceReference:r.current.sourceReference,
      approvedRevision:r.current.approvedRevision,
      provenance:P.reconcile(r,bindings.get(r.recordId)||[])}));
    const verifiedCount=correlated.filter(r=>r.provenance.status==='corroborated').length;
    return {scope:'internal_enrollments_with_optional_signed_sis_corroboration',
      externalSISVerified:correlated.length>0&&verifiedCount===correlated.length,
      externalSISVerifiedCount:verifiedCount,
      cohortId:input.cohortId,capacityStudents:cohort.current.capacityStudents,
      enrolledCount:correlated.length,students:correlated};
  }catch(err){fail(err);}
});
exports.academyDepartmentCalendar=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId','from','to'].includes(k)))
      throw new Error('invalid_argument');
    const actor=await currentActor(request,input.institutionId);
    const p=T.paths(db,input.institutionId,input.departmentId);
    await currentGrant(p,actor,'view');
    const snap=await p.records.where('departmentId','==',input.departmentId).limit(301).get();
    if(snap.size>300)throw new Error('department_record_limit');
    const live=snap.docs.map(doc=>doc.data()).filter(r=>r.institutionId===input.institutionId&&
      r.departmentId===input.departmentId&&r.current?.active===true).map(r=>
      ({...r.current,recordId:r.recordId,type:r.type}));
    const events=L.calendar({from:input.from,to:input.to,
      terms:live.filter(r=>r.type==='term'),holidays:live.filter(r=>r.type==='holiday'),
      sessions:live.filter(r=>r.type==='session'),
      exceptions:live.filter(r=>r.type==='exception')});
    L.assertNoScheduleConflict(events);
    const enrolledCounts=new Map();
    for(const r of live.filter(r=>r.type==='enrollment'))
      enrolledCounts.set(r.cohortId,(enrolledCounts.get(r.cohortId)||0)+1);
    return {scope:'approved_internal_schedule',externalSISVerified:false,
      events:events.map(e=>({...e,enrolledCount:enrolledCounts.get(e.cohortId)||0})),
      holidays:live.filter(r=>r.type==='holiday'&&
        L.inDateRange(r.date,input.from,input.to)).map(r=>({date:r.date,title:r.title})),
      timeZones:[...new Set(live.filter(r=>r.type==='term').map(r=>r.timeZone))]};
  }catch(err){fail(err);}
});
exports.academyDepartmentReconciliation=onCall({...OPTIONS,timeoutSeconds:60},async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_reconciliation_request');
    const actor=await currentActor(request,input.institutionId,true);
    const p=T.paths(db,input.institutionId,input.departmentId);
    await currentGrant(p,actor,'approve');
    const [records,catalog,counts,official]=await Promise.all([
      p.records.where('departmentId','==',input.departmentId).limit(301).get(),
      p.root.collection('academy_catalog').limit(501).get(),
      p.counters.where('departmentId','==',input.departmentId).limit(301).get(),
      p.root.collection('academy_official_results').limit(1001).get(),
    ]);
    if(records.size>300||catalog.size>500||counts.size>300||official.size>1000)
      throw new Error('reconciliation_limit');
    const rows=records.docs.map(d=>d.data());
    // Each departmental row must match its latest server audit; a forged state
    // must block the report, never silently count as an approved fact.
    for(let offset=0;offset<rows.length;offset+=25){
      await Promise.all(rows.slice(offset,offset+25).map(async row=>{
        if(row.institutionId!==input.institutionId||row.departmentId!==input.departmentId||
          !Number.isSafeInteger(row.revision)||row.revision<1)
          throw new Error('department_audit_integrity_failed');
        const event=await p.audit.doc(`${row.recordId}_r${row.revision}`).get();
        if(!event.exists||!L.auditMatches(row,event.data()))
          throw new Error('department_audit_integrity_failed');
      }));
    }
    const results=[];
    for(let offset=0;offset<official.docs.length;offset+=25){
      await Promise.all(official.docs.slice(offset,offset+25).map(async d=>{
        const row=d.data();
        if(row.institutionId!==input.institutionId||row.recordId!==d.id)
          throw new Error('official_result_cross_institution');
        if(!row.current)return;
        const proof=await p.root.collection('academy_official_audit')
          .doc(row.current.approvalAuditId).get();
        I.assertApprovedProvenance({institutionId:input.institutionId,recordId:d.id,
          row,audit:proof.exists?proof.data():null});
        const result=I.projectApproved(row);
        if(result)results.push(result);
      }));
    }
    return {...R.reconcile({institutionId:input.institutionId,departmentId:input.departmentId,
      rows,catalog:catalog.docs.map(d=>({...d.data(),recordId:d.id})),
      counters:counts.docs.map(d=>d.data()),results}),asOf:now()};
  }catch(err){fail(err);}
});
