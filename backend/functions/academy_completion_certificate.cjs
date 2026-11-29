'use strict';
// Internal completion certificate: never writes official grades, SIS credits or accreditation.
const {randomBytes,createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Batch=require('./academy_completion_batch_logic.cjs');
const Receipt=require('./academy_prerequisite_receipt.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const SCOPE='internal_completion_certificate_not_accreditation';
const CODE=/^[a-f0-9]{32}$/;
const integer=(n,min=1)=>Number.isSafeInteger(n)&&n>=min;
function exact(input,keys){if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==keys.length||!keys.every(k=>Object.hasOwn(input,k)))throw Error('invalid_certificate_request');}
function code(v){if(typeof v!=='string'||!CODE.test(v))throw Error('invalid_certificate_code');return v;}
function rootFor(db,id){return db.collection('institutions').doc(L.identifier(id,L.INST));}
const certs=root=>root.collection('academy_completion_certificates');
const links=root=>root.collection('academy_completion_certificate_links');
const events=root=>root.collection('academy_completion_certificate_audit');
const sourceKey=(id,revision)=>createHash('sha256').update(JSON.stringify([id,revision])).digest('hex');
const reason=v=>{if(typeof v!=='string'||v.trim().length<12||v.length>500||/[\u0000-\u001f\u007f<>]/u.test(v))throw Error('invalid_certificate_reason');return v.trim();};
function validate(row,root,id){
 if(!row||row.code!==id||!CODE.test(id)||row.institutionId!==root.id||!['active','revoked'].includes(row.status)||!integer(row.revision)||row.revision!==(row.status==='active'?1:2)||!integer(row.sourceRevision)||!integer(row.courseRevision)||!integer(row.issuedAtMs)||!integer(row.lessonCount)||row.lessonCount>300||typeof row.courseTitle!=='string'||!row.courseTitle.trim()||row.courseTitle.length>200||!/^cc_[a-f0-9]{48}$/.test(row.sourceId)||!/^[a-f0-9]{64}$/.test(row.sourceDigest)||!L.UID.test(row.studentUid||'')||!L.ID.test(row.courseId||'')||!L.ID.test(row.cohortId||'')||!L.ID.test(row.enrollmentRecordId||'')||row.sourceId!==H.entryId('course',row.courseId,null,row.cohortId,row.enrollmentRecordId,row.studentUid)||!row.completedOn||L.date(row.completedOn)!==row.completedOn||(row.status==='revoked'&&(!L.UID.test(row.revokedBy||'')||!integer(row.revokedAtMs)||row.revokedAtMs<row.issuedAtMs||reason(row.revocationReason)!==row.revocationReason)))throw Error('certificate_integrity_failed');
 return row;
}
async function audited(tx,root,id){const s=await tx.get(certs(root).doc(code(id)));if(!s.exists)return null;const row=validate(s.data(),root,id),e=await tx.get(events(root).doc(`${id}_r${row.revision}`));if(!e.exists||e.data().code!==id||e.data().revision!==row.revision||e.data().digest!==Receipt.digest(row))throw Error('certificate_audit_integrity_failed');return row;}
const sourceRefs=root=>({courses:root.collection('academy_course_completions'),courseAudit:root.collection('academy_course_completion_audit'),lessons:root.collection('academy_lesson_completions'),lessonAudit:root.collection('academy_lesson_completion_audit')});
async function currentProof(tx,root,anc,row,proof){
 if(!row||row.status!=='approved'||row.courseRevision!==anc.course.revision||row.courseId!==anc.course.recordId||row.enrollmentRecordId!==proof.enrollmentRecordId||row.recordId!==H.entryId('course',row.courseId,null,row.cohortId,row.enrollmentRecordId,row.studentUid)||!L.UID.test(row.approverUid||'')||!row.completedOn||L.date(row.completedOn)!==row.completedOn)return false;
 const q=root.collection('academy_catalog').where('parentId','==',row.courseId).where('type','==','lesson').where('status','==','published').orderBy('__name__').limit(H.MAX_PUBLISHED_LESSONS+1);
 const probe=await tx.get(q);
 if(probe.size>H.MAX_PUBLISHED_LESSONS){return row.batchVersion===1&&integer(row.lessonCount,101)&&row.lessonCount<=300&&row.catalogEpoch===await Batch.getEpoch(tx,root,row.courseId)&&row.studentEpoch===await Batch.getEpoch(tx,root,row.courseId,row.recordId);}
 const result=await Proof.evaluateCourse(tx,sourceRefs(root),root,anc,row.studentUid,row.cohortId,proof);
 return result.allApproved&&row.lessonCount===result.lessonCount&&row.lessonSetDigest===result.lessonSetDigest;
}
function view(row,includeCode=true){return {scope:SCOPE,...(includeCode?{code:row.code}:{}),courseTitle:row.courseTitle,courseId:row.courseId,completedOn:row.completedOn,issuedAtMs:row.issuedAtMs,lessonCount:row.lessonCount,status:row.status,revision:row.revision};}
function saveEvent(tx,db,root,row,actor,action,timestamp){tx.create(events(root).doc(`${row.code}_r${row.revision}`),{code:row.code,revision:row.revision,digest:Receipt.digest(row),action,actor,at:timestamp()});tx.create(db.collection('foundation_audit').doc(),{actor,action:`completion_certificate_${action}`,institutionId:root.id,target:row.code,revision:row.revision,createdAt:timestamp()});}
// Dependency injection for deterministic transaction tests, never from callable inputs.
async function issue({db,auth,input,timestamp,now=Date.now(),makeCode=()=>randomBytes(16).toString('hex'),ancestry=Course.courseAncestry,learner=T.learner,proofCheck=currentProof}){
 exact(input,['institutionId','courseId','cohortId']);const root=rootFor(db,input.institutionId);L.member(auth,root.id,['student']);const courseId=L.identifier(input.courseId),cohortId=L.identifier(input.cohortId);
 return db.runTransaction(async tx=>{const anc=await ancestry(tx,root,root.id,courseId),{proof}=await learner(tx,{root},auth,anc,cohortId);const id=H.entryId('course',courseId,null,cohortId,proof.enrollmentRecordId,auth.uid),r=sourceRefs(root),source=await Proof.record(tx,r.courses,r.courseAudit,id,root.id,'course');
  if(!source||source.studentUid!==auth.uid||source.cohortId!==cohortId||!await proofCheck(tx,root,anc,source,proof))throw Error('certificate_completion_not_current');
  const key=sourceKey(id,source.revision),link=links(root).doc(key),prior=await tx.get(link);
  if(prior.exists){const row=await audited(tx,root,prior.data().code);if(!row||row.sourceId!==id||row.sourceRevision!==source.revision||row.sourceDigest!==Receipt.digest(source)||row.studentUid!==auth.uid)throw Error('certificate_link_integrity_failed');return {certificate:view(row),existing:true};}
  const token=code(makeCode());const row=validate({code:token,institutionId:root.id,studentUid:auth.uid,courseId,cohortId,enrollmentRecordId:proof.enrollmentRecordId,courseTitle:anc.course.title,sourceId:id,sourceRevision:source.revision,sourceDigest:Receipt.digest(source),courseRevision:source.courseRevision,lessonCount:source.lessonCount,completedOn:source.completedOn,issuedAtMs:now,status:'active',revision:1},root,token);
  tx.create(certs(root).doc(token),row);tx.create(link,{code:token});saveEvent(tx,db,root,row,auth.uid,'issued',timestamp);return {certificate:view(row),existing:false};
 });
}
async function verify({db,auth,input,ancestry=Course.courseAncestry,proofCheck=currentProof,lookupOwner}){
 exact(input,['institutionId','code','claimantUid']);const root=rootFor(db,input.institutionId);L.member(auth,root.id);const uid=L.identifier(input.claimantUid,L.UID),id=code(input.code);
 if(lookupOwner){const owner=await lookupOwner(uid);if(!owner||owner.uid!==uid||owner.disabled!==false||owner.emailVerified!==true||owner.customClaims?.institutionId!==root.id||owner.customClaims?.role!=='student')return {scope:SCOPE,status:'not_verified'};}
 return db.runTransaction(tx=>verifyInTx({tx,root,id,uid,ancestry,proofCheck}));
}
async function verifyInTx({tx,root,id,uid,ancestry=Course.courseAncestry,proofCheck=currentProof}){const row=await audited(tx,root,id);if(!row||row.studentUid!==uid)return {scope:SCOPE,status:'not_verified'};if(row.status==='revoked')return {scope:SCOPE,status:'revoked'};const r=sourceRefs(root),source=await Proof.record(tx,r.courses,r.courseAudit,row.sourceId,root.id,'course');if(!source||source.revision!==row.sourceRevision||Receipt.digest(source)!==row.sourceDigest||source.status!=='approved')return {scope:SCOPE,status:'stale'};
  let anc;try{anc=await ancestry(tx,root,root.id,row.courseId);}catch(e){if(['course_ancestor_not_published','course_department_required'].includes(e.message))return {scope:SCOPE,status:'stale'};throw e;}
  if(!await proofCheck(tx,root,anc,source,{enrollmentRecordId:row.enrollmentRecordId}))return {scope:SCOPE,status:'stale'};
  return {scope:SCOPE,status:'verified',certificate:view(row,false)};
}
async function list({db,auth,input}){exact(input,['institutionId','cursor']);const root=rootFor(db,input.institutionId);L.member(auth,root.id,['student']);let q=certs(root).where('studentUid','==',auth.uid).orderBy('__name__');if(input.cursor!==null)q=q.startAfter(code(input.cursor));return db.runTransaction(async tx=>{const page=await tx.get(q.limit(21)),items=[];for(const d of page.docs.slice(0,20)){const row=await audited(tx,root,d.id);if(row.studentUid!==auth.uid)throw Error('certificate_integrity_failed');items.push(view(row));}return {scope:SCOPE,items,nextCursor:page.size>20?items.at(-1).code:null};});}
async function revoke({db,auth,input,timestamp,now=Date.now()}){const actor=assertRoot(auth);exact(input,['institutionId','code','expectedRevision','reason']);const root=rootFor(db,input.institutionId),id=code(input.code),why=reason(input.reason);return db.runTransaction(async tx=>{const row=await audited(tx,root,id);if(!row||row.status!=='active'||input.expectedRevision!==row.revision)throw Error('certificate_revision_conflict');const next=validate({...row,status:'revoked',revision:2,revokedBy:actor,revokedAtMs:now,revocationReason:why},root,id);tx.set(certs(root).doc(id),next);saveEvent(tx,db,root,next,actor,'revoked',timestamp);return {certificate:view(next)};});}
async function inspect({db,auth,input}){assertRoot(auth);exact(input,['institutionId','code']);const root=rootFor(db,input.institutionId);return db.runTransaction(async tx=>{const row=await audited(tx,root,code(input.code));if(!row)throw Error('certificate_not_found');return {certificate:view(row)};});}
module.exports={SCOPE,validate,sourceKey,currentProof,issue,verify,list,revoke,inspect,audited,rootFor,certs,events,view,code,exact,verifyInTx};
