'use strict';
const D=require('./academy_department_enterprise_logic.cjs');
const C=require('./academy_discovery_contract.cjs');
const {verifyCourseEnrollment}=require('./academy_internal_course_link.cjs');
async function verifiedCohort(tx,root,auth,departmentId,cohortId){const s=await tx.get(root.collection('academy_department_records').doc(cohortId));const r=s.exists?s.data():null;if(!r||r.type!=='cohort'||r.recordId!==cohortId||r.institutionId!==root.id||r.departmentId!==departmentId||r.current?.active!==true)throw Error('discovery_cohort_unavailable');const trackId=C.id(r.current.trackId),disciplineId=C.id(r.current.specializationId);await verifyCourseEnrollment({tx,root,auth,institutionId:root.id,courseContext:{departmentId,cohortId,trackId},disciplineId,studentUid:auth.uid,right:'self'});return {cohortId,departmentId,trackId,disciplineId,title:C.title(r.current.title)};}
async function cohorts(tx,root,auth,p){return C.page(tx,root.collection('academy_department_memberships').where('studentUid','==',auth.uid),p.cursor,async d=>{const r=d.data();if(r.studentUid!==auth.uid||r.institutionId!==root.id||r.active!==true)return null;try{const dep=C.id(r.departmentId),cohort=C.id(r.cohortId);if(d.id!==D.enrollmentKey(dep,cohort,auth.uid))return null;return await verifiedCohort(tx,root,auth,dep,cohort);}catch(_){return null;}});}
module.exports={verifiedCohort,cohorts};
