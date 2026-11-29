'use strict';
/** Two-person activation of an already-out-of-band pinned SIS/HR public key.
 * The admins cannot create trust from an unpinned key. */
const D=require('./academy_department_enterprise_logic.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const ALLOWED=['institutionId','departmentId','sourceId','keyId','kind',
  'action','reason','expectedRevision'];
function validateInput(input,auth){
  D.assertActor(auth,input?.institutionId,'admin');
  if(!input||typeof input!=='object'||Array.isArray(input)||
    Object.keys(input).some(k=>!ALLOWED.includes(k))||
    !/^[A-Za-z0-9_-]{1,120}$/.test(input.departmentId||'')||
    !/^[A-Za-z0-9_.-]{3,80}$/.test(input.sourceId||'')||
    !/^[A-Za-z0-9_.-]{3,80}$/.test(input.keyId||'')||
    !['enrollment','staff'].includes(input.kind)||
    !['enable','disable'].includes(input.action)||
    !Number.isSafeInteger(input.expectedRevision)||
    input.expectedRevision<0||input.expectedRevision>1000000||
    typeof input.reason!=='string'||input.reason.trim().length<10||
    input.reason.length>1000)throw new Error('invalid_source_governance_request');
  return input;
}
function planProposal({input,auth,policy,previous}){
  validateInput(input,auth);
  const revision=previous?.revision||0;
  if(revision!==input.expectedRevision)throw new Error('revision_conflict');
  if(previous?.workflowStatus==='submitted')throw new Error('source_under_review');
  if(input.action==='enable'&&previous?.active===true&&
    previous.approvedPolicyDigest===P.policyDigest(policy))throw new Error('source_already_enabled');
  if(input.action==='disable'&&previous?.active!==true)
    throw new Error('source_already_disabled');
  return {schemaVersion:1,institutionId:input.institutionId,
    departmentId:input.departmentId,sourceId:input.sourceId,
    keyId:input.keyId,kind:input.kind,
    revision:revision+1,workflowStatus:'submitted',
    active:previous?.active===true,approvedPolicyDigest:previous?.approvedPolicyDigest||null,
    approvedByUid:previous?.approvedByUid||null,
    approvedProposerUid:previous?.approvedProposerUid||null,
    lastReviewerUid:previous?.lastReviewerUid||null,lastEditorUid:auth.uid,
    pending:{active:input.action==='enable',reason:input.reason.trim(),
      policyDigest:P.policyDigest(policy)}};
}
function planDecision({input,auth,policy,previous}){
  D.assertActor(auth,input?.institutionId,'admin');
  if(!input||typeof input!=='object'||Array.isArray(input)||
    Object.keys(input).some(k=>!['institutionId','departmentId',
      'sourceId','keyId','kind','action','expectedRevision'].includes(k))||
    !['approve','reject'].includes(input.action)||
    !Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<1||
    !previous||previous.revision!==input.expectedRevision)
    throw new Error('invalid_source_governance_decision');
  if(previous.workflowStatus!=='submitted'||!previous.pending)
    throw new Error('invalid_source_transition');
  if(previous.lastEditorUid===auth.uid)throw new Error('separation_of_duties');
  if(previous.pending.policyDigest!==P.policyDigest(policy))
    throw new Error('source_policy_changed_during_review');
  const approved=input.action==='approve';
  return {...previous,revision:previous.revision+1,
    workflowStatus:approved?'approved':'rejected',
    active:approved?previous.pending.active:previous.active,
    approvedPolicyDigest:approved?previous.pending.policyDigest:previous.approvedPolicyDigest,
    approvedByUid:approved?auth.uid:previous.approvedByUid,
    approvedProposerUid:approved?previous.lastEditorUid:previous.approvedProposerUid,
    pending:null,lastReviewerUid:auth.uid};
}
function assertApprovedSource(doc,policy){
  if(!doc||doc.active!==true||doc.approvedPolicyDigest!==P.policyDigest(policy)||
    !doc.approvedByUid||!doc.approvedProposerUid||
    doc.approvedByUid===doc.approvedProposerUid)
    throw new Error('external_source_not_independently_approved');
  return true;
}
function publicSummary(doc,policy,departmentId){
  let active=false;
  try{active=assertApprovedSource(doc,policy)&&policy.active===true;}
  catch(_){/* an unapproved or stale policy is not active */}
  return {departmentId,sourceId:policy.sourceId,keyId:policy.keyId,
    kind:policy.kind,purpose:policy.purpose,authorizationRef:policy.authorizationRef,
    validUntil:policy.validUntil,environmentEnabled:policy.active,
    revision:doc?.revision||0,workflowStatus:doc?.workflowStatus||'unconfigured',
    active,
    pending:doc?.pending?{active:doc.pending.active,reason:doc.pending.reason}:null,
    lastEditorUid:doc?.lastEditorUid||null,lastReviewerUid:doc?.lastReviewerUid||null};
}
module.exports={validateInput,planProposal,planDecision,assertApprovedSource,publicSummary};
