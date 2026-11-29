'use strict';
/** An independently reviewed identity link is additional institutional evidence,
 * not proof that the external SIS/HR itself issued or authorized the mapping. */
const D=require('./academy_department_enterprise_logic.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const ID=/^[A-Za-z0-9_.:-]{1,160}$/;
const SOURCE=/^[A-Za-z0-9_.-]{3,80}$/;
const REF=/^[A-Za-z0-9_.:/-]{12,160}$/;
const PROPOSAL=['institutionId','departmentId','sourceId','keyId','kind',
  'subjectUid','externalPersonId','action','reason','evidenceReference','expectedRevision'];
const DECISION=['institutionId','departmentId','sourceId','keyId','kind',
  'subjectUid','externalPersonId','action','expectedRevision'];
function identifiers(input,auth,keys){
  D.assertActor(auth,input?.institutionId,'admin');
  if(!input||typeof input!=='object'||Array.isArray(input)||
    Object.keys(input).some(key=>!keys.includes(key))||
    !SOURCE.test(input.sourceId||'')||!SOURCE.test(input.keyId||'')||
    !['enrollment','staff'].includes(input.kind)||
    !ID.test(input.externalPersonId||''))throw new Error('invalid_identity_mapping_request');
  D.assertId(input.departmentId);D.assertUid(input.subjectUid);
}
function validateProposal(input,auth){
  identifiers(input,auth,PROPOSAL);
  if(!['link','unlink'].includes(input.action)||
    !Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<0||
    input.expectedRevision>1000000||
    typeof input.reason!=='string'||input.reason.trim().length<15||
    input.reason.length>1000||!REF.test(input.evidenceReference||''))
    throw new Error('invalid_identity_mapping_request');
  return input;
}
function validateDecision(input,auth){
  identifiers(input,auth,DECISION);
  if(!['approve','reject'].includes(input.action)||
    !Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<1||
    input.expectedRevision>1000000)
    throw new Error('invalid_identity_mapping_decision');
  return input;
}
function immutable(before,input){
  if(before&&(before.institutionId!==input.institutionId||
    before.departmentId!==input.departmentId||before.sourceId!==input.sourceId||
    before.keyId!==input.keyId||before.kind!==input.kind||
    before.subjectUid!==input.subjectUid||
    before.externalPersonId!==input.externalPersonId))
    throw new Error('identity_mapping_immutable');
}
function planProposal({input,auth,policy,previous}){
  validateProposal(input,auth);immutable(previous,input);
  const revision=previous?.revision||0;
  if(revision!==input.expectedRevision)throw new Error('revision_conflict');
  if(previous?.workflowStatus==='submitted')throw new Error('identity_mapping_under_review');
  if(input.action==='link'&&previous?.active===true&&
    previous.approvedPolicyDigest===P.policyDigest(policy))
    throw new Error('identity_mapping_already_active');
  if(input.action==='unlink'&&previous?.active!==true)
    throw new Error('identity_mapping_already_inactive');
  return {schemaVersion:1,institutionId:input.institutionId,
    departmentId:input.departmentId,sourceId:input.sourceId,
    keyId:input.keyId,kind:input.kind,subjectUid:input.subjectUid,
    externalPersonId:input.externalPersonId,revision:revision+1,
    workflowStatus:'submitted',active:previous?.active===true,
    approvedPolicyDigest:previous?.approvedPolicyDigest||null,
    approvedByUid:previous?.approvedByUid||null,
    approvedProposerUid:previous?.approvedProposerUid||null,
    lastEditorUid:auth.uid,lastReviewerUid:previous?.lastReviewerUid||null,
    evidenceReference:previous?.evidenceReference||null,
    pending:{active:input.action==='link',reason:input.reason.trim(),
      evidenceReference:input.evidenceReference,
      policyDigest:P.policyDigest(policy)}};
}
function planDecision({input,auth,policy,previous}){
  validateDecision(input,auth);immutable(previous,input);
  if(!previous||previous.revision!==input.expectedRevision)
    throw new Error('revision_conflict');
  if(previous.workflowStatus!=='submitted'||!previous.pending)
    throw new Error('invalid_identity_mapping_transition');
  if(previous.lastEditorUid===auth.uid)throw new Error('separation_of_duties');
  if(previous.pending.policyDigest!==P.policyDigest(policy))
    throw new Error('identity_mapping_policy_changed');
  const approved=input.action==='approve';
  return {...previous,revision:previous.revision+1,
    workflowStatus:approved?'approved':'rejected',
    active:approved?previous.pending.active:previous.active,
    approvedPolicyDigest:approved?previous.pending.policyDigest:previous.approvedPolicyDigest,
    approvedByUid:approved?auth.uid:previous.approvedByUid,
    approvedProposerUid:approved?previous.lastEditorUid:previous.approvedProposerUid,
    evidenceReference:approved?previous.pending.evidenceReference:previous.evidenceReference,
    pending:null,lastReviewerUid:auth.uid};
}
function assertEffective(doc,statement,policy){
  if(!doc||doc.active!==true||
    doc.institutionId!==statement.institutionId||
    doc.departmentId!==statement.departmentId||
    doc.sourceId!==statement.sourceId||doc.keyId!==statement.keyId||
    doc.kind!==statement.kind||doc.subjectUid!==statement.record.subjectUid||
    doc.externalPersonId!==statement.record.externalPersonId||
    doc.approvedPolicyDigest!==P.policyDigest(policy)||
    !doc.approvedByUid||!doc.approvedProposerUid||
    doc.approvedByUid===doc.approvedProposerUid||
    !REF.test(doc.evidenceReference||''))
    throw new Error('identity_mapping_not_independently_approved');
  return true;
}
function publicSummary(doc){
  return {institutionId:doc.institutionId,departmentId:doc.departmentId,
    sourceId:doc.sourceId,keyId:doc.keyId,kind:doc.kind,
    subjectUid:doc.subjectUid,externalPersonId:doc.externalPersonId,
    revision:doc.revision,workflowStatus:doc.workflowStatus,
    active:doc.active===true,evidenceReference:doc.evidenceReference,
    pending:doc.pending?{active:doc.pending.active,reason:doc.pending.reason,
      evidenceReference:doc.pending.evidenceReference}:null,
    lastEditorUid:doc.lastEditorUid,lastReviewerUid:doc.lastReviewerUid};
}
module.exports={validateProposal,validateDecision,planProposal,planDecision,
  assertEffective,publicSummary,immutable};
