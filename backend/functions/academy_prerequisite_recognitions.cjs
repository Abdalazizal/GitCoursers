'use strict';
/** Manual, independently reviewed credential recognition. An approved recognition
 * grants one *prerequisite* only; it never creates a certificate or official grade.
 * It is keyed to the verified student, current course and cohort.
 */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const Receipt=require('./academy_prerequisite_receipt.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
const STATES=new Set(['submitted','approved','rejected','revoked']);
const TYPES=new Set(['certificate','equivalency']);
const SHA=/^[a-f0-9]{64}$/;
function key(inst,course,cohort,student,type,credential){
  for(const x of [inst,course,cohort,student,type,credential])if(typeof x!=='string'||!x)throw Error('invalid_recognition_key');
  return 'prc_'+createHash('sha256').update(JSON.stringify([inst,course,cohort,student,type,credential])).digest('hex').slice(0,48);
}
function validate(r,id,root,course,cohort,student,type,credential){
  if(!r||r.recordId!==id||r.recordId!==key(root.id,course,cohort,student,type,credential)||
    r.institutionId!==root.id||r.courseId!==course||r.cohortId!==cohort||
    r.studentUid!==student||r.credentialType!==type||r.credentialId!==credential||
    !STATES.has(r.status)||!Number.isSafeInteger(r.revision)||r.revision<1||
    typeof r.requesterUid!=='string'||!r.requesterUid||
    typeof r.issuer!=='string'||r.issuer.length<3||r.issuer.length>160||
    typeof r.reference!=='string'||r.reference.length<4||r.reference.length>200||
    !SHA.test(r.evidenceSha256||'')||typeof r.expiresOn!=='string'||
    r.expiresOn!==L.date(r.expiresOn)||
    (r.status==='approved'&&(!r.approverUid||r.approverUid===r.requesterUid)))
    throw Error('prerequisite_recognition_integrity_failed');
  return r;
}
async function audited(tx,root,id,course,cohort,student,type,credential){
  const snap=await tx.get(root.collection('academy_prerequisite_recognitions').doc(id));
  if(!snap.exists)return null;
  const row=validate(snap.data(),id,root,course,cohort,student,type,credential);
  const receipt=await tx.get(root.collection('academy_prerequisite_recognition_audit').doc(`${id}_r${row.revision}`));
  if(!receipt.exists||receipt.data()?.recordId!==id||receipt.data()?.revision!==row.revision||
    receipt.data()?.digest!==Receipt.digest(row))throw Error('prerequisite_recognition_audit_failed');
  return row;
}
async function isRecognized(tx,root,courseId,cohortId,studentUid,type,credentialId,now){
  if(!TYPES.has(type))throw Error('invalid_recognition_type');
  const id=key(root.id,courseId,cohortId,studentUid,type,credentialId);
  const row=await audited(tx,root,id,courseId,cohortId,studentUid,type,credentialId);
  if(!row||row.status!=='approved')return false;
  const day=now.toISOString().slice(0,10);
  return !row.expiresOn||row.expiresOn>=day;
}
function publicRow(row){if(!row)return null;return {recordId:row.recordId,credentialType:row.credentialType,
  credentialId:row.credentialId,studentUid:row.studentUid,courseId:row.courseId,
  cohortId:row.cohortId,issuer:row.issuer,reference:row.reference,
  evidenceSha256:row.evidenceSha256,expiresOn:row.expiresOn,status:row.status,
  revision:row.revision,requesterUid:row.requesterUid,
  approverUid:row.approverUid||null,
  warning:'Independently reviewed prerequisite recognition, NOT issuance or independent issuer verification'};}
async function run({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId);
  const type=input.credentialType,credential=L.identifier(input.credentialId),
    student=L.identifier(input.studentUid,L.UID),cohort=L.identifier(input.cohortId);
  if(!TYPES.has(type))throw Error('invalid_recognition_type');
  const action=input.action,role=L.member(auth,inst);
  if(role==='student'&&(action!=='recognitionStatus'||student!==auth.uid))
    throw Error('permission_denied');
  if(!['recognitionRequest','recognitionReview','recognitionRevoke','recognitionStatus'].includes(action))
    throw Error('invalid_recognition_action');
  const root=db.collection('institutions').doc(inst),id=key(inst,courseId,cohort,student,type,credential);
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    if(role==='student'){
      await require('./academy_training_assignments_transaction.cjs').learner(tx,{root},auth,anc,cohort,{readOnlyEligibilityPreview:true});
    }else{
      await Cohort.permission(tx,root,anc,auth,action==='recognitionStatus'?'view':'approve');
    }
    const old=await audited(tx,root,id,courseId,cohort,student,type,credential);
    if(action==='recognitionStatus')return {item:publicRow(old),scope:'student_credential_recognition_only'};
    if(role!=='admin')throw Error('permission_denied');
    await Proof.employeeProof(tx,root,auth,anc,cohort,student,'approve');
    L.revision(input.expectedRevision,old?.revision||0);
    let next;
    if(action==='recognitionRequest'){
      if(old&&!['rejected','revoked'].includes(old.status))throw Error('recognition_request_locked');
      const issuer=input.issuer,reference=input.reference,evidence=input.evidenceSha256,
        expires=L.date(input.expiresOn??'');
      if(typeof issuer!=='string'||issuer.trim().length<3||issuer.length>160||
        typeof reference!=='string'||reference.trim().length<4||reference.length>200||
        !SHA.test(evidence||'')||(expires&&expires<now().toISOString().slice(0,10)))
        throw Error('invalid_recognition_evidence');
      next={recordId:id,institutionId:inst,courseId,cohortId:cohort,studentUid:student,
        credentialType:type,credentialId:credential,issuer:issuer.trim(),reference:reference.trim(),
        evidenceSha256:evidence,expiresOn:expires,status:'submitted',revision:(old?.revision||0)+1,
        requesterUid:auth.uid,approverUid:null,reason:'',};
    }else{
      if(!old)throw Error('recognition_not_found');
      if(typeof input.reason!=='string'||input.reason.trim().length<10||input.reason.length>500)
        throw Error('recognition_reason_required');
      if(action==='recognitionReview'){
        if(old.status!=='submitted'||old.requesterUid===auth.uid)
          throw Error('recognition_separation_of_duties');
        if(!['approve','reject'].includes(input.decision))throw Error('invalid_recognition_decision');
        next={...old,status:input.decision==='approve'?'approved':'rejected',
          approverUid:auth.uid,reason:input.reason.trim(),revision:old.revision+1};
      }else{
        if(old.status!=='approved'||old.requesterUid===auth.uid)
          throw Error('recognition_revoke_not_allowed');
        next={...old,status:'revoked',reason:input.reason.trim(),
          approverUid:auth.uid,revision:old.revision+1};
      }
    }
    validate(next,id,root,courseId,cohort,student,type,credential);
    // All reads, including current epoch, MUST precede the writes.
    const Epoch=require('./academy_prerequisite_evidence_epoch.cjs');
    await Epoch.bump(tx,root,cohort,serverTimestamp);
    if(old)tx.set(root.collection('academy_prerequisite_recognitions').doc(id),
      {...next,createdAt:old.createdAt,updatedAt:serverTimestamp()});
    else tx.create(root.collection('academy_prerequisite_recognitions').doc(id),
      {...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    tx.create(root.collection('academy_prerequisite_recognition_audit').doc(`${id}_r${next.revision}`),{
      recordId:id,revision:next.revision,digest:Receipt.digest(next),actorUid:auth.uid,
      action,at:serverTimestamp(),schemaVersion:1});
    return {item:publicRow(next),requiresIndependentReview:next.status==='submitted'};
  });
}
module.exports={key,validate,audited,isRecognized,publicRow,run};
