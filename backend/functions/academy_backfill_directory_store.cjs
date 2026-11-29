'use strict';
const C=require('./academy_backfill_directory_contract.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const {courseAncestry}=require('./academy_course_progress_transaction.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {id}=require('./academy_discovery_contract.cjs');
function cohortMatches(row,key,root,anc){return row?.recordId===key&&row.type==='cohort'&&row.institutionId===root.id&&row.departmentId===anc.department.recordId&&row.current?.active===true&&row.current.trackId===anc.track.recordId&&row.current.specializationId===anc.discipline.recordId;}
async function verifiedCohort(tx,root,anc,row,key){if(!cohortMatches(row,key,root,anc))return false;const audit=await tx.get(root.collection('academy_department_audit').doc(`${key}_r${row.revision}`));return audit.exists&&D.auditMatches(row,audit.data());}
const title=(row,key)=>typeof row.title==='string'&&row.title.trim()&&row.title.length<=200?row.title:key;
async function scan(db,p){const root=db.collection('institutions').doc(p.institutionId);return db.runTransaction(async tx=>{
 if(p.action==='courses')return C.page(tx,root.collection('academy_catalog').where('type','==','course').where('status','==','published'),p.cursor,async d=>{try{const anc=await courseAncestry(tx,root,root.id,d.id);return {courseId:d.id,title:title(anc.course,d.id),programId:anc.program.recordId,departmentId:anc.department.recordId};}catch(_){return null;}});
 const anc=await courseAncestry(tx,root,root.id,p.courseId);
 if(p.action==='lessons')return C.page(tx,root.collection('academy_catalog').where('parentId','==',p.courseId).where('type','==','lesson').where('status','==','published'),p.cursor,async d=>{const r=d.data();return r.recordId===d.id&&r.institutionId===root.id&&anc.course.outline.some(u=>u.id===r.unitId)?{lessonId:d.id,title:title(r,d.id),unitId:id(r.unitId)}:null;});
 if(p.action==='cohorts')return C.page(tx,root.collection('academy_department_records').where('departmentId','==',anc.department.recordId).where('type','==','cohort'),p.cursor,async d=>{const r=d.data();return await verifiedCohort(tx,root,anc,r,d.id)?{cohortId:d.id,title:title(r.current,d.id)}:null;});
 const lesson=await T.ancestry(tx,root,root.id,p.lessonId);if(lesson.course.recordId!==p.courseId)throw Error('invalid_backfill_directory_course');
 const s=await tx.get(root.collection('academy_department_records').doc(p.cohortId));if(!s.exists||!await verifiedCohort(tx,root,anc,s.data(),p.cohortId))throw Error('invalid_backfill_directory_cohort');
 return C.page(tx,root.collection('academy_department_memberships').where('cohortId','==',p.cohortId).where('active','==',true),p.cursor,async d=>{const r=d.data();if(r.institutionId!==root.id||r.departmentId!==anc.department.recordId||r.cohortId!==p.cohortId||r.active!==true)return null;let uid;try{uid=id(r.studentUid,L.UID);}catch(_){return null;}if(d.id!==D.enrollmentKey(anc.department.recordId,p.cohortId,uid))return null;return {studentUid:uid,previewDigest:null};});
 });}
module.exports={scan,cohortMatches,verifiedCohort};
