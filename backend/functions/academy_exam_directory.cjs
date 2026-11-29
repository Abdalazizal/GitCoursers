'use strict';
const {txAll}=require('./tx_all.cjs');
const D = require('./academy_department_enterprise_logic.cjs');
const E = require('./academy_examination_logic.cjs');
const {assertExamStaff, readExam, examWindow} = require('./academy_exam_eligibility.cjs');
const {verifyCourseEnrollment} = require('./academy_internal_course_link.cjs');
const {publishedParent} = require('./academy_internal_results_transaction.cjs');
const {officialId} = require('./academy_exam_official.cjs');

// The additional document determines whether a continuation exists. Exam
// definitions can approach Firestore's 1 MiB document limit.
const PAGE_SIZE = 8;

function checkRequest(input) {
  const extra = {cohorts: [], exams: ['cohortId'], attempts: ['examId']};
  if (!input || !Object.hasOwn(extra, input.action) ||
      Object.keys(input).some(k => !['institutionId','action','cursor','expectedActorUid',...extra[input.action]].includes(k)))
    throw new Error('invalid_directory_request');
  D.assertInstitution(input.institutionId);
  if (input.cursor != null) D.assertId(input.cursor);
  if (Object.hasOwn(input,'expectedActorUid')) D.assertUid(input.expectedActorUid);
  for (const key of extra[input.action]) D.assertId(input[key]);
}

async function page(tx, query, cursor, project) {
  let ordered = query.orderBy('__name__');
  if (cursor != null) ordered = ordered.startAfter(cursor);
  const snap = await tx.get(ordered.limit(PAGE_SIZE + 1));
  const docs = snap.docs.slice(0, PAGE_SIZE);
  const rows = await txAll(docs.map(project));
  return {items: rows.filter(row => row !== null),
    nextCursor: snap.size > PAGE_SIZE ? docs.at(-1).id : null};
}

async function cohortRegistration(tx, root, auth, cohortId) {
  const records = root.collection('academy_department_records');
  const cohortSnap = await tx.get(records.doc(cohortId));
  const cohort = cohortSnap.data();
  if (!cohort || cohort.institutionId !== root.id || cohort.type !== 'cohort' ||
      cohort.recordId !== cohortId || cohort.current?.active !== true || !cohort.current.trackId)
    return null;
  const {departmentId} = cohort;
  const key = D.enrollmentKey(departmentId, cohortId, auth.uid);
  const membership = (await tx.get(root.collection('academy_department_memberships').doc(key))).data();
  if (!membership || membership.active !== true || membership.studentUid !== auth.uid ||
      membership.departmentId !== departmentId || membership.cohortId !== cohortId) return null;
  const disciplineId = cohort.current.specializationId;
  const courseContext = {departmentId, cohortId, trackId: cohort.current.trackId};
  let proof;
  try {
    proof = await verifyCourseEnrollment({tx,root,auth,institutionId:root.id,
      courseContext,disciplineId,studentUid:auth.uid,right:'self'});
    await publishedParent(tx,root,root.id,disciplineId);
  } catch (err) {
    // An independently retired term, track or registration can outlive its
    // membership index entry. Continue paging other legitimate memberships.
    if (['course_department_not_published','course_not_published','course_cohort_mismatch',
        'course_term_or_enrollment_invalid','active_course_enrollment_required',
        'specialization_not_published','field_not_published'].includes(err.message)) return null;
    throw err;
  }
  const [term,enrollment] = await txAll([
    tx.get(records.doc(cohort.current.termId)),tx.get(records.doc(proof.enrollmentRecordId))]);
  return {cohort,term:term.data().current,enrolledOn:enrollment.data().current.enrolledOn};
}

async function runExamDirectory({db,auth,input,getUser}) {
  checkRequest(input);
  const {institutionId,action,cursor} = input;
  const allowed = action === 'attempts' ? ['teacher','admin'] : ['student'];
  if (!auth || !allowed.includes(auth.token?.role) || auth.token.email_verified !== true ||
      auth.token.institutionId !== institutionId) throw new Error('permission_denied');
  D.assertUid(auth.uid);
  if (input.expectedActorUid !== undefined && input.expectedActorUid !== auth.uid)
    throw new Error('permission_denied');
  const user = await getUser(auth.uid);
  if (!user || user.uid !== auth.uid || user.disabled || !user.emailVerified ||
      user.customClaims?.institutionId !== institutionId || user.customClaims?.role !== auth.token.role)
    throw new Error('permission_denied');
  const root = db.collection('institutions').doc(institutionId);
  return db.runTransaction(async tx => {
    if (action === 'cohorts') {
      const q = root.collection('academy_department_memberships').where('studentUid','==',auth.uid);
      return page(tx,q,cursor,async doc => {
        const member = doc.data();
        if (member.active !== true || member.studentUid !== auth.uid ||
            doc.id !== D.enrollmentKey(member.departmentId,member.cohortId,auth.uid)) return null;
        const registration = await cohortRegistration(tx,root,auth,D.assertId(member.cohortId));
        return registration ? {id:member.cohortId,title:registration.cohort.current.title} : null;
      });
    }
    if (action === 'exams') {
      const registration = await cohortRegistration(tx,root,auth,input.cohortId);
      if (!registration) throw new Error('permission_denied');
      const {cohort,term,enrolledOn} = registration;
      const q = root.collection('academy_examinations').where('cohortId','==',input.cohortId);
      return page(tx,q,cursor,async doc => {
        const exam = doc.data();
        if (exam.status !== 'approved' || exam.examId !== doc.id ||
            exam.institutionId !== institutionId || exam.departmentId !== cohort.departmentId ||
            exam.cohortId !== input.cohortId || exam.courseId !== cohort.current.trackId) return null;
        const {date} = examWindow(exam,term.timeZone);
        if (!D.inDateRange(date,term.startDate,term.endDate) || date < enrolledOn) return null;
        await E.verifyExamAudit(tx,root,exam);
        return {id:exam.examId,title:exam.title,startAt:exam.startAt,endAt:exam.endAt};
      });
    }
    const exam = await readExam({tx,root,examId:input.examId,institutionId});
    await assertExamStaff({tx,root,exam,auth,right:'view'});
    const q = root.collection('academy_exam_attempts').where('examId','==',exam.examId);
    return page(tx,q,cursor,async doc => {
      const row = doc.data();
      if (row.institutionId !== institutionId || row.examId !== exam.examId ||
          row.examRevision !== exam.revision || doc.id !== officialId(exam.examId,row.studentUid))
        throw new Error('attempt_context_changed');
      const event = (await tx.get(root.collection('academy_exam_attempt_audit')
        .doc(doc.id + '_r' + row.revision))).data();
      if (!event || event.digest !== D.digestState(row)) throw new Error('attempt_integrity_failed');
      return {id:row.studentUid,status:row.status,revision:row.revision,
        ...(row.appeal ? {appealStatus:row.appeal.status} : {})};
    });
  });
}

module.exports = {runExamDirectory};
