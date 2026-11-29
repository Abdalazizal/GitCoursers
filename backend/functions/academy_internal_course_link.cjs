'use strict';
const {txAll}=require('./tx_all.cjs');
/** Bind internally approved results to one independently approved enrollment.
 * This proves internal institutional linkage, NOT LMS/SIS provenance. */
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');

function parseCourseContext(value){
  if(value===undefined||value===null)return null;
  if(!value||typeof value!=='object'||Array.isArray(value)||
    Object.keys(value).sort().join(',')!=='cohortId,departmentId,trackId')
    throw new Error('invalid_course_context');
  for(const key of ['departmentId','cohortId','trackId'])D.assertId(value[key]);
  return {departmentId:value.departmentId,cohortId:value.cohortId,trackId:value.trackId};
}

async function assertCourseGrant({tx,root,auth,institutionId,courseContext,right}){
  const link=parseCourseContext(courseContext);
  if(!link||!['edit','approve'].includes(right))throw new Error('invalid_course_context');
  D.assertActor(auth,institutionId,right==='approve'?'admin':undefined);
  const snap=await tx.get(root.collection('academy_department_access').doc(
    T.accessKey(link.departmentId,auth.uid)));
  D.assertAccess(auth,snap.exists?snap.data():null,link.departmentId,right);
}

async function verifyCourseEnrollment({tx,root,auth,institutionId,courseContext,
  disciplineId,studentUid,right,examDate}){
  const link=parseCourseContext(courseContext);
  if(!link||!['edit','approve','self'].includes(right)||!root||!tx||!auth)
    throw new Error('invalid_course_context');
  if(right==='self'){
    if(auth.uid!==studentUid||auth.token?.role!=='student'||
      auth.token.institutionId!==institutionId||auth.token.email_verified!==true)
      throw new Error('permission_denied');
  }else D.assertActor(auth,institutionId,right==='approve'?'admin':undefined);
  D.assertId(disciplineId);D.assertUid(studentUid);
  const catalog=root.collection('academy_catalog');
  const [departmentSnap,specSnap,trackSnap]=await txAll([
    tx.get(catalog.doc(link.departmentId)),tx.get(catalog.doc(disciplineId)),
    tx.get(catalog.doc(link.trackId)),
  ]);
  const department=departmentSnap.exists?departmentSnap.data():null;
  const spec=specSnap.exists?specSnap.data():null;
  const track=trackSnap.exists?trackSnap.data():null;
  if(right!=='self')await assertCourseGrant({tx,root,auth,institutionId,courseContext:link,right});
  if(!department||department.recordId!==link.departmentId||
    department.institutionId!==institutionId||department.type!=='department'||
    department.status!=='published'||
    !spec||spec.recordId!==disciplineId||spec.institutionId!==institutionId||
    spec.type!=='discipline'||spec.status!=='published'||
    spec.departmentId!==link.departmentId||spec.parentId!==department.parentId)
    throw new Error('course_department_not_published');
  if(!track||track.recordId!==link.trackId||track.institutionId!==institutionId||
    track.type!=='track'||track.status!=='published'||track.parentId!==disciplineId)
    throw new Error('course_not_published');

  const operations=root.collection('academy_department_records');
  const membershipSnap=await tx.get(root.collection('academy_department_memberships').doc(
    D.enrollmentKey(link.departmentId,link.cohortId,studentUid)));
  const membership=membershipSnap.exists?membershipSnap.data():null;
  if(!membership||membership.active!==true||
    membership.departmentId!==link.departmentId||
    membership.cohortId!==link.cohortId||membership.studentUid!==studentUid||
    !membership.recordId)throw new Error('active_course_enrollment_required');
  D.assertId(membership.recordId);
  const [cohortSnap,enrollmentSnap]=await txAll([
    tx.get(operations.doc(link.cohortId)),tx.get(operations.doc(membership.recordId)),
  ]);
  const cohort=cohortSnap.exists?cohortSnap.data():null;
  const enrollment=enrollmentSnap.exists?enrollmentSnap.data():null;
  if(!cohort||cohort.type!=='cohort'||cohort.recordId!==link.cohortId||
    cohort.institutionId!==institutionId||cohort.departmentId!==link.departmentId||
    cohort.current?.active!==true||cohort.current.trackId!==link.trackId||
    cohort.current.specializationId!==disciplineId)
    throw new Error('course_cohort_mismatch');
  if(!enrollment||enrollment.type!=='enrollment'||
    enrollment.recordId!==membership.recordId||
    enrollment.institutionId!==institutionId||enrollment.departmentId!==link.departmentId||
    enrollment.current?.active!==true||enrollment.current.studentUid!==studentUid||
    enrollment.current.cohortId!==link.cohortId)
    throw new Error('active_course_enrollment_required');
  const [termSnap,cohortAuditSnap,enrollmentAuditSnap]=await txAll([
    tx.get(operations.doc(D.assertId(cohort.current.termId))),
    tx.get(root.collection('academy_department_audit').doc(
      `${link.cohortId}_r${cohort.revision}`)),
    tx.get(root.collection('academy_department_audit').doc(
      `${membership.recordId}_r${enrollment.revision}`)),
  ]);
  const term=termSnap.exists?termSnap.data():null;
  if(!term||term.type!=='term'||term.recordId!==cohort.current.termId||
    term.institutionId!==institutionId||term.departmentId!==link.departmentId||
    term.current?.active!==true||
    !D.inDateRange(enrollment.current.enrolledOn,term.current.startDate,term.current.endDate))
    throw new Error('course_term_or_enrollment_invalid');
  if(examDate!==undefined&&(!D.inDateRange(examDate,term.current.startDate,term.current.endDate)||
    examDate<enrollment.current.enrolledOn))throw new Error('exam_outside_enrollment_period');
  const termAuditSnap=await tx.get(root.collection('academy_department_audit').doc(
    `${term.recordId}_r${term.revision}`));
  if(!cohortAuditSnap.exists||!D.auditMatches(cohort,cohortAuditSnap.data())||
    !enrollmentAuditSnap.exists||!D.auditMatches(enrollment,enrollmentAuditSnap.data())||
    !termAuditSnap.exists||!D.auditMatches(term,termAuditSnap.data()))
    throw new Error('course_record_audit_failed');
  return {enrollmentRecordId:membership.recordId,
    enrollmentRevision:enrollment.revision,cohortRevision:cohort.revision};
}
module.exports={parseCourseContext,assertCourseGrant,verifyCourseEnrollment};
