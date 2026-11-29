'use strict';
const {txAll}=require('./tx_all.cjs');
/** Pure Admin-SDK adapter: every state change and immutable audit event are in
 * one Firestore transaction. This module can be tested with a fake Firestore. */
const {assertManualRoute,planDraft,planDecision,assertStudent,makeAudit}=
  require('./academy_internal_results_logic.cjs');
const {verifyCourseEnrollment,assertCourseGrant}=
  require('./academy_internal_course_link.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const INST=/^[A-Za-z0-9_-]{3,80}$/;
function paths(db,institutionId,recordId) {
  if(!INST.test(institutionId||'') || !ID.test(recordId||''))
    throw new Error('invalid_identifier');
  const root=db.collection('institutions').doc(institutionId);
  return {root,ref:root.collection('academy_official_results').doc(recordId)};
}
async function publishedParent(tx,root,institutionId,disciplineId) {
  if(!ID.test(disciplineId||'')) throw new Error('invalid_discipline');
  const specialization=await tx.get(root.collection('academy_catalog').doc(disciplineId));
  if(!specialization.exists || specialization.data().institutionId!==institutionId ||
    specialization.data().recordId!==disciplineId ||
    specialization.data().type!=='discipline' ||
    specialization.data().status!=='published' ||
    !ID.test(specialization.data().parentId||''))
    throw new Error('specialization_not_published');
  const fieldId=specialization.data().parentId;
  const parent=await tx.get(root.collection('academy_catalog').doc(fieldId));
  if(!parent.exists || parent.data().institutionId!==institutionId ||
    parent.data().recordId!==fieldId || parent.data().type!=='field' ||
    parent.data().status!=='published') throw new Error('field_not_published');
  return fieldId;
}
// The general register also contains exam-derived grades. Reuse the live
// department grant on its read paths just as the examination desk does.
function officialReadScope(tx,root,auth) {
  const grants=new Map();
  return async row=>{
    if(!row || row.institutionId!==root.id || auth.token?.institutionId!==root.id ||
      (auth.token.role!=='admin' && row.lastEditorUid!==auth.uid))return false;
    if(!row.examId)return true;
    const dept=D.assertId(row.courseContext?.departmentId);
    if(!grants.has(dept)){
      const key=T.accessKey(dept,auth.uid);
      grants.set(dept,txAll([
        tx.get(root.collection('academy_department_access').doc(key)),
        tx.get(root.collection('academy_catalog').doc(dept)),
      ]).then(([grantSnap,catalogSnap])=>{
        const grant=grantSnap.data(), catalog=catalogSnap.data();
        if(!catalog || catalog.institutionId!==root.id || catalog.recordId!==dept ||
          catalog.status!=='published' || catalog.type!=='department')return false;
        try {D.assertAccess(auth,grant,dept,'view');return true;}
        catch(error){if(error.message==='department_permission_denied')return false;throw error;}
      }));
    }
    return grants.get(dept);
  };
}
async function saveOfficialDraft({db,auth,input,student,serverTimestamp,now}) {
  if(typeof serverTimestamp!=='function' || typeof now!=='function')
    throw new TypeError('Server time is required');
  assertManualRoute(input);
  const {root,ref}=paths(db,input.institutionId,input.recordId);
  // A former/disabled student must not block an authorized withdrawal of a
  // previously approved result. New evidence and corrections still require
  // currently verified student identity.
  if(input.mode!=='revoke')assertStudent(student,input.studentUid,input.institutionId);
  return db.runTransaction(async tx=>{
    const snap=await tx.get(ref);
    const before=snap.exists?snap.data():null;
    assertManualRoute(before);
    const fieldId=input.mode==='revoke'&&before?.current?
      before.fieldId:await publishedParent(tx,root,input.institutionId,input.disciplineId);
    const next=planDraft(auth,input,before,fieldId);
    const courseContext=next.pending?.courseContext ?? next.courseContext;
    if(courseContext){
      if(input.mode==='revoke')await assertCourseGrant({tx,root,auth,
        institutionId:input.institutionId,courseContext,right:'edit'});
      else await verifyCourseEnrollment({tx,root,auth,institutionId:input.institutionId,
        courseContext,disciplineId:input.disciplineId,
        studentUid:input.studentUid,right:'edit'});
    }
    const audit=makeAudit({action:'save',actorUid:auth.uid,before,after:next,at:now()});
    tx.set(ref,{...next,updatedAt:serverTimestamp()});
    tx.create(root.collection('academy_official_audit').doc(audit.auditId),
      {...audit,loggedAt:serverTimestamp()});
    return {recordId:next.recordId,revision:next.revision,status:next.workflowStatus};
  });
}
async function decideOfficial({db,auth,input,student,serverTimestamp,now}) {
  if(typeof serverTimestamp!=='function' || typeof now!=='function' ||
      Object.keys(input).some(k=>!['institutionId','recordId','action','expectedRevision'].includes(k)))
    throw new Error('invalid_decision');
  assertManualRoute(input);
  const {root,ref}=paths(db,input.institutionId,input.recordId);
  return db.runTransaction(async tx=>{
    const snap=await tx.get(ref);
    if(!snap.exists)throw new Error('not_found');
    const before=snap.data();
    assertManualRoute(before);
    if(before.institutionId!==input.institutionId || before.recordId!==input.recordId)
      throw new Error('immutable_identity');
    if(input.action==='submit' && before.lastEditorUid!==auth.uid)
      throw new Error('permission_denied');
    if(input.action==='approve') {
      if(before.pending?.mode!=='revoke'){
        assertStudent(student,before.studentUid,input.institutionId);
        const fieldId=await publishedParent(tx,root,input.institutionId,before.disciplineId);
        if(fieldId!==before.fieldId)throw new Error('catalog_parent_changed');
      }
    }
    let courseVerification=null;
    const courseContext=before.pending?.courseContext ?? before.courseContext;
    if(courseContext){
      const right=input.action==='submit'?'edit':'approve';
      if(input.action==='approve'&&before.pending?.mode!=='revoke')
        courseVerification=await verifyCourseEnrollment({tx,root,auth,
          institutionId:input.institutionId,courseContext,
          disciplineId:before.disciplineId,studentUid:before.studentUid,right});
      else await assertCourseGrant({tx,root,auth,institutionId:input.institutionId,
        courseContext,right});
    }
    const at=now();
    const next=planDecision(auth,{action:input.action,
      expectedRevision:input.expectedRevision},before,at,courseVerification);
    const audit=makeAudit({action:input.action,actorUid:auth.uid,before,after:next,at});
    if(input.action==='approve'){
      // Both a new approved official result and an approved withdrawal alter
      // the prerequisite evidence. Bump within the same publication commit.
      await require('./academy_prerequisite_evidence_epoch.cjs').bump(
        tx,root,courseContext?.cohortId||'',serverTimestamp);
    }
    tx.set(ref,{...next,updatedAt:serverTimestamp()});
    tx.create(root.collection('academy_official_audit').doc(audit.auditId),
      {...audit,loggedAt:serverTimestamp()});
    return {recordId:next.recordId,revision:next.revision,status:next.workflowStatus};
  });
}
module.exports={saveOfficialDraft,decideOfficial,publishedParent,officialReadScope};
