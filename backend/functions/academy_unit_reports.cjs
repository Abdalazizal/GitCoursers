'use strict';
/** PII-free, audit-backed pages of stored lesson completion decisions per unit.
 * Not a unique-student count, full-enrolment denominator or completion rate.
 */
const G=require('./academy_unit_availability_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const {employeeProof,record}=require('./academy_lesson_completion_transaction.cjs');
const PAGE=6;
async function runUnitReport({db,input,auth}){
  const inst=G.identifier(input?.institutionId,G.INST),courseId=G.identifier(input?.courseId),
    unitId=G.identifier(input?.unitId),cohortId=G.identifier(input?.cohortId);
  const cursor=input.cursor==null?null:G.identifier(input.cursor);
  const status=input.status??'all';
  const lessonFilter=input.lessonId==null?'':G.identifier(input.lessonId);
  const freshness=input.freshness??'all';
  if(!['all','current','stale'].includes(freshness))
    throw Error('invalid_unit_report_freshness');
  const fromOn=input.fromOn??'',toOn=input.toOn??'';
  const date=(v)=>typeof v==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&
    !Number.isNaN(new Date(`${v}T00:00:00.000Z`).getTime())&&
    new Date(`${v}T00:00:00.000Z`).toISOString().slice(0,10)===v;
  if(fromOn&&!date(fromOn)||toOn&&!date(toOn)||fromOn&&toOn&&fromOn>toOn)
    throw Error('invalid_unit_report_window');
  if(!['all','requested','verified','approved','rejected','revoked'].includes(status))
    throw Error('invalid_unit_report_status');
  L.member(auth,inst,['admin']);
  const root=db.collection('institutions').doc(inst);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    await C.staffAccess(tx,{root},auth,anc);
    if(!anc.course.outline.some(u=>u.id===unitId))throw Error('unit_not_found');
    let q=root.collection('academy_lesson_completions').where('courseId','==',courseId)
      .where('cohortId','==',cohortId).orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const page=await tx.get(q.limit(PAGE+1));
    const rows=[];
    for(const doc of page.docs.slice(0,PAGE)){
      const row=await record(tx,root.collection('academy_lesson_completions'),
        root.collection('academy_lesson_completion_audit'),doc.id,inst,'lesson');
      if(!row||row.courseId!==courseId||row.cohortId!==cohortId)throw Error('report_integrity_failed');
      const lessonSnap=await tx.get(root.collection('academy_catalog').doc(row.lessonId));
      const lesson=lessonSnap.exists?lessonSnap.data():null;
      if(!lesson||lesson.recordId!==row.lessonId||lesson.parentId!==courseId||
        lesson.type!=='lesson'||lesson.institutionId!==inst)throw Error('report_lesson_integrity_failed');
      if(lesson.unitId!==unitId||status!=='all'&&status!==row.status||
        lessonFilter&&lessonFilter!==row.lessonId)continue;
      const eventOn=row.completedOn||row.requestedOn;
      if((fromOn&&(!eventOn||eventOn<fromOn))||
        (toOn&&(!eventOn||eventOn>toOn)))continue;
      const valid=row.status==='approved'&&lesson.status==='published'&&
        row.lessonRevision===lesson.revision&&row.courseRevision===anc.course.revision;
      if(freshness==='current'&&!valid||freshness==='stale'&&valid)continue;
      const proof=await employeeProof(tx,root,auth,anc,cohortId,row.studentUid,'approve');
      const id=H.entryId('lesson',courseId,row.lessonId,cohortId,
        proof.enrollmentRecordId,row.studentUid);
      if(id!==doc.id||row.enrollmentRecordId!==proof.enrollmentRecordId)
        throw Error('report_enrollment_integrity_failed');
      rows.push({lessonId:row.lessonId,status:row.status,recordedOn:eventOn||null,
        revision:row.revision,current:valid});
    }
    const summary={};for(const row of rows)summary[row.status]=(summary[row.status]||0)+1;
    return {courseId,courseRevision:anc.course.revision,unitId,cohortId,status,freshness,items:rows,summary,
      nextCursor:page.size>PAGE?page.docs[PAGE-1]?.id:null,
      hasMore:page.size>PAGE,scope:'saved_audited_decisions_page_only',
      notice:'not_a_cohort_rate_no_unique_student_denominator'};
  });
}
module.exports={runUnitReport,PAGE};
