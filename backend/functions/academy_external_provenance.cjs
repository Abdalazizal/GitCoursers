'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const E=require('./academy_external_provenance_transaction.cjs');
const G=require('./academy_external_source_governance_logic.cjs');
const GT=require('./academy_external_source_governance_transaction.cjs');
const I=require('./academy_external_identity_logic.cjs');
const IT=require('./academy_external_identity_transaction.cjs');
const db=getFirestore(),authService=getAuth();
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:60};
function manifest({required=false}={}){
  if(!process.env.SHCA_EXTERNAL_TRUST_MANIFEST){
    if(required)throw new Error('source_trust_not_provisioned');
    return [];
  }
  return P.readManifest(process.env.SHCA_EXTERNAL_TRUST_MANIFEST);
}
async function actor(request,institutionId){
  const uid=D.assertActor(request.auth,institutionId,'admin');
  let user;
  try{user=await authService.getUser(uid);}catch(_){throw new Error('permission_denied');}
  checkInstitutionSession(request.auth,user);
  if(user.disabled||!user.emailVerified||user.customClaims?.institutionId!==institutionId||
    user.customClaims?.role!=='admin')throw new Error('permission_denied');
  return request.auth;
}
function fail(error){
  if(error instanceof HttpsError)throw error;
  const message=String(error?.message||error);
  if(['permission_denied','department_permission_denied','source_department_not_authorized',
    'signed_subject_identity_mismatch'].includes(message))
    throw new HttpsError('permission-denied',message);
  if(['source_sequence_conflict','source_event_replay_conflict','revision_conflict',
    'source_under_review','identity_mapping_under_review'].includes(message))
    throw new HttpsError('aborted',message);
  // No raw framework/database errors or signed body echoed to an API client.
  throw new HttpsError('failed-precondition',
    /^[a-z_]+$/.test(message)?message:'External source verification failed');
}
exports.academyDepartmentExternalImport=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId','envelope'].includes(k))||
      !input.envelope?.statement||
      input.institutionId!==input.envelope.statement.institutionId||
      input.departmentId!==input.envelope.statement.departmentId)
      throw new Error('invalid_external_attestation');
    const auth=await actor(request,input.institutionId);
    let subject;
    try{subject=await authService.getUser(input.envelope.statement.record.subjectUid);}
    catch(_){throw new Error('unverified_department_identity');}
    D.assertIdentity(subject,input.envelope.statement.record.subjectUid,
      input.institutionId,input.envelope.statement.kind);
    return E.commit({db,auth,envelope:input.envelope,manifest:manifest({required:true}),
      now:()=>new Date().toISOString(),serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(error){fail(error);}
});
exports.academyDepartmentExternalStatus=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_external_request');
    const auth=await actor(request,input.institutionId);
    const p=T.paths(db,input.institutionId,input.departmentId);
    const department=await p.catalog.get();
    if(!department.exists||department.data().status!=='published'||
      department.data().institutionId!==input.institutionId||
      department.data().type!=='department')throw new Error('department_not_published');
    const access=await p.access.doc(T.accessKey(input.departmentId,auth.uid)).get();
    D.assertAccess(auth,access.exists?access.data():null,input.departmentId,'view');
    const snapshot=await p.records.where('departmentId','==',input.departmentId).limit(301).get();
    if(snapshot.size>300)throw new Error('department_record_limit');
    const rows=snapshot.docs.map(x=>x.data()).filter(r=>
      r.institutionId===input.institutionId&&r.departmentId===input.departmentId&&
      ['enrollment','staff'].includes(r.type));
    const bindings=await E.collect({db,institutionId:input.institutionId,
      departmentId:input.departmentId,manifest:manifest(),rows});
    const records=rows.map(r=>({recordId:r.recordId,kind:r.type,
      subjectUid:r.current?.studentUid||r.current?.userUid||null,
      internalStatus:r.workflowStatus,internalRevision:r.current?.approvedRevision||null,
      provenance:P.reconcile(r,bindings.get(r.recordId)||[])}));
    const summary=Object.fromEntries(['corroborated','internal_only','conflict',
      'external_revoked','integrity_failed','internal_inactive'].map(status=>
      [status,records.filter(r=>r.provenance.status===status).length]));
    return {scope:'internal_external_correlated_not_academic_achievement',
      records,summary,externalSourceProvisioned:manifest().length>0};
  }catch(error){fail(error);}
});
/** Governance never accepts public keys from clients. All source identities
 * and scoped public keys come from the operator-provisioned manifest. */
exports.academyDepartmentExternalSourcePropose=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await actor(request,input.institutionId);
    return await GT.propose({db,auth,input,manifest:manifest({required:true}),
      now:()=>new Date().toISOString(),serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(error){fail(error);}
});
exports.academyDepartmentExternalSourceDecision=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await actor(request,input.institutionId);
    return await GT.decide({db,auth,input,manifest:manifest({required:true}),
      now:()=>new Date().toISOString(),serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(error){fail(error);}
});
exports.academyDepartmentExternalSourceList=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_external_request');
    const auth=await actor(request,input.institutionId);
    D.assertId(input.departmentId);
    const p=T.paths(db,input.institutionId,input.departmentId);
    const [catalog,access]=await Promise.all([
      p.catalog.get(),p.access.doc(T.accessKey(input.departmentId,auth.uid)).get()]);
    if(!catalog.exists||catalog.data().status!=='published'||
      catalog.data().type!=='department'||
      catalog.data().institutionId!==input.institutionId)
      throw new Error('department_not_published');
    D.assertAccess(auth,access.exists?access.data():null,input.departmentId,'view');
    const policies=manifest().filter(x=>x.institutionId===input.institutionId&&
      x.departments.includes(input.departmentId));
    const sources=await Promise.all(policies.map(async policy=>{
      const src=GT.refs(db,input.institutionId,policy,input.departmentId);
      const snap=await src.doc.get();
      return G.publicSummary(snap.exists?snap.data():null,policy,input.departmentId);
    }));
    return {sources,sourceCount:sources.length,scope:'pinned_sources_two_person_governance'};
  }catch(error){fail(error);}
});
exports.academyDepartmentExternalSourceAudit=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId',
      'sourceId','keyId','kind','afterRevision'].includes(k)))
      throw new Error('invalid_external_request');
    const auth=await actor(request,input.institutionId);
    D.assertId(input.departmentId);
    const policies=manifest().filter(x=>x.institutionId===input.institutionId&&
      x.departments.includes(input.departmentId)&&x.sourceId===input.sourceId&&
      x.keyId===input.keyId&&x.kind===input.kind);
    if(policies.length!==1)throw new Error('source_trust_not_provisioned');
    const p=T.paths(db,input.institutionId,input.departmentId);
    const [department,access]=await Promise.all([
      p.catalog.get(),p.access.doc(T.accessKey(input.departmentId,auth.uid)).get()]);
    if(!department.exists||department.data().status!=='published'||
      department.data().type!=='department'||
      department.data().institutionId!==input.institutionId)
      throw new Error('department_not_published');
    D.assertAccess(auth,access.exists?access.data():null,input.departmentId,'approve');
    return await GT.history({db,institutionId:input.institutionId,
      departmentId:input.departmentId,policy:policies[0],
      afterRevision:input.afterRevision??0});
  }catch(error){fail(error);}
});
async function verifyMappedUser(input){
  let user;
  try{user=await authService.getUser(input.subjectUid);}
  catch(_){throw new Error('unverified_department_identity');}
  D.assertIdentity(user,input.subjectUid,input.institutionId,input.kind);
}
exports.academyDepartmentExternalIdentityPropose=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await actor(request,input.institutionId);
    I.validateProposal(input,auth);
    if(input.action==='link')await verifyMappedUser(input);
    return await IT.propose({db,auth,input,manifest:manifest({required:true}),
      now:()=>new Date().toISOString(),serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(error){fail(error);}
});
exports.academyDepartmentExternalIdentityDecision=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    const auth=await actor(request,input.institutionId);
    I.validateDecision(input,auth);
    if(input.action==='approve'){
      // Recheck the account at review time even if the proposal was valid.
      const r=IT.refs(db,input),snap=await r.link.get();
      if(!snap.exists)throw new Error('identity_mapping_not_found');
      if(snap.data().pending?.active===true)await verifyMappedUser(input);
    }
    return await IT.decide({db,auth,input,manifest:manifest({required:true}),
      now:()=>new Date().toISOString(),serverTimestamp:()=>FieldValue.serverTimestamp()});
  }catch(error){fail(error);}
});
exports.academyDepartmentExternalIdentityList=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_identity_mapping_request');
    const auth=await actor(request,input.institutionId);
    const p=T.paths(db,input.institutionId,input.departmentId);
    const [catalog,access]=await Promise.all([
      p.catalog.get(),p.access.doc(T.accessKey(input.departmentId,auth.uid)).get()]);
    if(!catalog.exists||catalog.data().status!=='published'||
      catalog.data().type!=='department'||catalog.data().institutionId!==input.institutionId)
      throw new Error('department_not_published');
    D.assertAccess(auth,access.exists?access.data():null,input.departmentId,'approve');
    const snap=await db.collection('institutions').doc(input.institutionId)
      .collection('academy_external_identity_links')
      .where('departmentId','==',input.departmentId).limit(201).get();
    if(snap.size>200)throw new Error('identity_mapping_list_limit');
    return {links:snap.docs.map(doc=>I.publicSummary(doc.data())).filter(link=>
      link.institutionId===input.institutionId&&link.departmentId===input.departmentId),
      scope:'institutionally_reviewed_identity_links_not_external_identity_proof'};
  }catch(error){fail(error);}
});
exports.academyDepartmentExternalIdentityAudit=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId','kind',
      'sourceId','keyId','subjectUid','externalPersonId','afterRevision'].includes(k)))
      throw new Error('invalid_identity_mapping_request');
    const auth=await actor(request,input.institutionId);
    D.assertId(input.departmentId);D.assertUid(input.subjectUid);
    const p=T.paths(db,input.institutionId,input.departmentId);
    const [catalog,access]=await Promise.all([
      p.catalog.get(),p.access.doc(T.accessKey(input.departmentId,auth.uid)).get()]);
    if(!catalog.exists||catalog.data().status!=='published'||
      catalog.data().type!=='department'||catalog.data().institutionId!==input.institutionId)
      throw new Error('department_not_published');
    D.assertAccess(auth,access.exists?access.data():null,input.departmentId,'approve');
    const policies=manifest().filter(x=>x.institutionId===input.institutionId&&
      x.departments.includes(input.departmentId)&&x.sourceId===input.sourceId&&
      x.keyId===input.keyId&&x.kind===input.kind);
    if(policies.length!==1)throw new Error('source_trust_not_provisioned');
    return await IT.history({db,statement:input,policy:policies[0],
      afterRevision:input.afterRevision??0});
  }catch(error){fail(error);}
});
