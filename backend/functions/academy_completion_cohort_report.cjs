'use strict';
/** Audit-backed, PII-free, bounded administrative report of SAVED course completion
 * decisions. NOT a current completion-rate or enrolment census. */
const L=require('./academy_training_assignments_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Dept=require('./academy_department_enterprise_transaction.cjs');
const PAGE=5;
const SCOPE='stored_internal_completion_decisions_page_only_not_live_course_completion_rate';
async function runCompletionCohortReport({db,input,auth}){
  const inst=L.identifier(input.institutionId,L.INST);
  const courseId=L.identifier(input.courseId),cohortId=L.identifier(input.cohortId);
  const uid=L.identifier(auth?.uid,L.UID);
  if(L.member(auth,inst,['admin'])!=='admin')throw new Error('permission_denied');
  if(!['approved','revoked'].includes(input.status))throw new Error('invalid_report_status');
  const cursor=input.cursor==null?null:L.identifier(input.cursor);
  const root=db.collection('institutions').doc(inst);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    const grant=await tx.get(root.collection('academy_department_access')
      .doc(Dept.accessKey(anc.department.recordId,uid)));
    D.assertAccess(auth,grant.exists?grant.data():null,anc.department.recordId,'approve');
    let q=root.collection('academy_course_completions').where('courseId','==',courseId)
      .where('cohortId','==',cohortId).where('status','==',input.status)
      .orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const page=await tx.get(q.limit(PAGE+1)),docs=page.docs.slice(0,PAGE);
    const {record,employeeProof}=require('./academy_lesson_completion_transaction.cjs');
    const items=[];
    for(const doc of docs){
      const row=await record(tx,root.collection('academy_course_completions'),
        root.collection('academy_course_completion_audit'),doc.id,inst,'course');
      if(!row||row.status!==input.status||row.courseId!==courseId||
        row.cohortId!==cohortId||row.lessonCount<1||
        row.lessonCount>H.MAX_PUBLISHED_LESSONS)throw new Error('completion_report_integrity_failed');
      // Recheck independent registration/admission for each stored entry, not
      // just the report requester's grant. Excludes previous enrollments.
      const proof=await employeeProof(tx,root,auth,anc,cohortId,row.studentUid,'approve');
      const expected=H.entryId('course',courseId,null,cohortId,
        proof.enrollmentRecordId,row.studentUid);
      if(doc.id!==expected||row.enrollmentRecordId!==proof.enrollmentRecordId)
        throw new Error('completion_report_binding_failed');
      // No studentUid, enrollment IDs, official grades, or member denominator.
      items.push({status:row.status,recordedOn:row.completedOn||null,
        lessonCount:row.lessonCount,revision:row.revision});
    }
    return {scope:SCOPE,courseId,cohortId,status:input.status,
      pageCount:items.length,items,nextCursor:page.size>PAGE?docs.at(-1).id:null,
      notice:'saved_audited_decisions_only_not_live_validity_or_cohort_rate'};
  });
}
module.exports={runCompletionCohortReport,PAGE,SCOPE};
