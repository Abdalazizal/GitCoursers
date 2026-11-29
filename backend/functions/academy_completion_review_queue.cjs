'use strict';
/** Department-scoped, cursor-paged review inbox: no direct student client reads. */
const L=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const PAGE=8;
async function runCompletionReviewQueue({db,input,auth}){
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId);
  const cohortId=L.identifier(input.cohortId);
  const uid=L.identifier(auth?.uid,L.UID);
  if(L.member(auth,inst,['admin'])!=='admin')throw new Error('permission_denied');
  if(input.status!=='requested'&&input.status!=='verified')
    throw new Error('invalid_review_queue_status');
  const cursor=input.cursor==null?null:L.identifier(input.cursor);
  const root=db.collection('institutions').doc(inst);
  const {record,employeeProof}=require('./academy_lesson_completion_transaction.cjs');
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    // Check department grant before issuing any query containing student identifiers.
    await C.staffAccess(tx,{root},auth,anc);
    // Department VIEW grant alone must not expose names/UIDs: require APPROVE right.
    const access=require('./academy_department_enterprise_transaction.cjs');
    const rights=require('./academy_department_enterprise_logic.cjs');
    const grant=await tx.get(root.collection('academy_department_access')
      .doc(access.accessKey(anc.department.recordId,uid)));
    rights.assertAccess(auth,grant.exists?grant.data():null,anc.department.recordId,'approve');
    let q=root.collection('academy_lesson_completions')
      .where('courseId','==',courseId).where('cohortId','==',cohortId)
      .where('status','==',input.status).orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const page=await tx.get(q.limit(PAGE+1)),docs=page.docs.slice(0,PAGE);
    const rows=[];
    for(const doc of docs){
      const row=await record(tx,root.collection('academy_lesson_completions'),
        root.collection('academy_lesson_completion_audit'),doc.id,inst,'lesson');
      if(!row||row.courseId!==courseId||row.cohortId!==cohortId||
        row.status!==input.status)throw new Error('completion_queue_integrity_failed');
      // Revalidate the exact student's independent SIS enrollment and admission.
      const proof=await employeeProof(tx,root,auth,anc,cohortId,row.studentUid,'approve');
      const expected=H.entryId('lesson',courseId,row.lessonId,cohortId,
        proof.enrollmentRecordId,row.studentUid);
      if(expected!==doc.id||row.enrollmentRecordId!==proof.enrollmentRecordId)
        throw new Error('completion_queue_binding_failed');
      const lesson=await tx.get(root.collection('academy_catalog').doc(row.lessonId));
      const data=lesson.exists?lesson.data():null;
      if(!data||data.recordId!==row.lessonId||data.type!=='lesson'||
        data.parentId!==courseId||data.institutionId!==inst||data.status!=='published')
        throw new Error('completion_queue_lesson_invalid');
      rows.push({recordId:doc.id,studentUid:row.studentUid,lessonId:row.lessonId,
        lessonTitle:data.title,status:row.status,revision:row.revision,
        requestedOn:row.requestedOn,verifiedBy:row.verifierUid||null,
        stale:row.lessonRevision!==data.revision||row.courseRevision!==anc.course.revision});
    }
    return {items:rows,nextCursor:page.size>PAGE?docs.at(-1).id:null,
      courseId,cohortId,status:input.status,scope:H.SCOPE};
  });
}
module.exports={runCompletionReviewQueue,PAGE};
