'use strict';
/** Institutional learning evidence: ONLY audited, published formative records.
 * Rows are anonymized. No official marks, grades, pass/fail or cohort denominator.
 * Cursor scans are bounded and support a complete, iterative export on the client.
 */
const G=require('./academy_unit_availability_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Q=require('./academy_practice_quizzes_logic.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const {employeeProof}=require('./academy_lesson_completion_transaction.cjs');
const PAGE=6,CATALOG_PAGE=4;
function validate(input){
  const kind=input?.kind??'assignments';
  if(!['assignments','quizzes'].includes(kind))throw Error('invalid_unit_evidence_kind');
  const filter=input?.status??'all';
  if(kind==='assignments'&&!['all','submitted','returned','reviewed'].includes(filter)||
    kind==='quizzes'&&!['all','attempted'].includes(filter))throw Error('invalid_unit_evidence_status');
  return {kind,filter};
}
async function vetted({tx,root,inst,courseId,unitId,lessonId}){
  const snap=await tx.get(root.collection('academy_catalog').doc(L.identifier(lessonId)));
  const row=snap.exists?snap.data():null;
  if(!row||row.institutionId!==inst||row.recordId!==lessonId||
    row.type!=='lesson'||row.parentId!==courseId||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    row.status!=='published')throw Error('unit_evidence_lesson_integrity_failed');
  return row.unitId===unitId?row:null;
}
async function runUnitEvidence({db,input,auth}){
  const inst=G.identifier(input?.institutionId,G.INST),courseId=G.identifier(input?.courseId),
    cohortId=G.identifier(input?.cohortId),unitId=G.identifier(input?.unitId);
  const cursor=input.cursor==null?null:G.identifier(input.cursor);
  const {kind,filter}=validate(input);
  L.member(auth,inst,['admin']);
  const root=db.collection('institutions').doc(inst),ac=T.context(db,inst),qc=P.context(db,inst);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    await C.staffAccess(tx,{root},auth,anc);
    if(!anc.course.outline.some(u=>u.id===unitId))throw Error('unit_not_found');
    const coll=kind==='assignments'?ac.submissions:qc.attempts;
    let q=coll.where('cohortId','==',cohortId).orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const scan=await tx.get(q.limit(PAGE+1)),docs=scan.docs.slice(0,PAGE),items=[];
    for(const doc of docs){
      const row=doc.data();
      if(!row||row.institutionId!==inst||row.cohortId!==cohortId||
        !L.UID.test(row.studentUid||''))throw Error('unit_evidence_integrity_failed');
      let lessonId,status,count,percentage=null,date,sourceId;
      if(kind==='assignments'){
        const sid=L.submissionId(row.assignmentId,row.studentUid);
        if(doc.id!==sid)throw Error('unit_evidence_integrity_failed');
        const source=await tx.get(ac.assignments.doc(L.identifier(row.assignmentId,L.HW)));
        const assignment=L.expectAssignment(source.exists?source.data():null,row.assignmentId,inst);
        await T.verifyEvent(tx,ac.audit,row.assignmentId,assignment);
        if(assignment.status!=='published')continue;
        const real=(await T.submissionRow(tx,ac,row.assignmentId,row.studentUid)).row;
        if(!real||real.cohortId!==cohortId)throw Error('unit_evidence_integrity_failed');
        ({status}=real);count=real.attempts;date=real.submittedOn;
        lessonId=assignment.lessonId;sourceId=row.assignmentId;
      }else{
        if(doc.id!==Q.attemptId(row.quizId,row.studentUid))throw Error('unit_evidence_integrity_failed');
        const source=await tx.get(qc.quizzes.doc(Q.quizId(row.quizId)));
        const quiz=Q.expectQuiz(source.exists?source.data():null,row.quizId,inst);
        await P.checkReceipt(tx,qc.audit,row.quizId,quiz);
        if(quiz.status!=='published')continue;
        const real=(await P.attemptRow(tx,qc,row.quizId,row.studentUid)).row;
        if(!real||real.cohortId!==cohortId)throw Error('unit_evidence_integrity_failed');
        status='attempted';count=real.count;percentage=real.bestPercentage;
        date=real.history.at(-1).submittedOn;lessonId=quiz.lessonId;sourceId=row.quizId;
      }
      const lesson=await vetted({tx,root,inst,courseId,unitId,lessonId});
      if(!lesson||filter!=='all'&&status!==filter)continue;
      // Inactive/old-enrollment evidence cannot influence the current cohort report.
      const proof=await employeeProof(tx,root,auth,anc,cohortId,row.studentUid,'approve');
      if(proof.enrollmentRecordId!==row.enrollmentRecordId)continue;
      if(typeof date!=='string'||!/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(date))
        throw Error('unit_evidence_date_invalid');
      items.push({lessonId,sourceId,kind,status,count,date,
        ...(percentage===null?{}:{bestPracticePercent:percentage})});
    }
    const summary={assignmentEvidence:0,quizEvidence:0,attempts:0,
      practicePercentSum:0,practicePercentCount:0};
    for(const item of items){
      if(item.kind==='assignments')summary.assignmentEvidence++;
      else{summary.quizEvidence++;summary.practicePercentSum+=item.bestPracticePercent;
        summary.practicePercentCount++;}
      summary.attempts+=item.count;
    }
    return {courseId,courseRevision:anc.course.revision,unitId,cohortId,kind,status:filter,items,summary,
      nextCursor:scan.size>PAGE?docs.at(-1)?.id:null,hasMore:scan.size>PAGE,
      scope:'audited_formative_evidence_page_no_pii',
      notice:'not_official_marks_not_unique_learners_not_cohort_rate'};
  });
}
/** Published workload by unit: safe to aggregate; never read student answers. */
async function runUnitCatalogAnalytics({db,input,auth}){
  const inst=G.identifier(input?.institutionId,G.INST),courseId=G.identifier(input?.courseId),
    unitId=G.identifier(input?.unitId),cursor=input.cursor==null?null:G.identifier(input.cursor);
  L.member(auth,inst,['admin','teacher']);
  const root=db.collection('institutions').doc(inst),ac=T.context(db,inst),qc=P.context(db,inst);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    await C.staffAccess(tx,{root},auth,anc);
    if(!anc.course.outline.some(u=>u.id===unitId))throw Error('unit_not_found');
    let q=root.collection('academy_catalog').where('parentId','==',courseId)
      .where('type','==','lesson').where('unitId','==',unitId)
      .where('status','==','published').orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const scan=await tx.get(q.limit(CATALOG_PAGE+1)),docs=scan.docs.slice(0,CATALOG_PAGE),items=[];
    for(const doc of docs){
      const lesson=await vetted({tx,root,inst,courseId,unitId,lessonId:doc.id});
      if(!lesson)throw Error('unit_evidence_lesson_integrity_failed');
      const assignments=await tx.get(ac.assignments.where('lessonId','==',doc.id).limit(41));
      const quizzes=await tx.get(qc.quizzes.where('lessonId','==',doc.id).limit(26));
      if(assignments.size>40||quizzes.size>25)throw Error('unit_activity_limit');
      let publishedAssignments=0,publishedQuizzes=0;
      for(const item of assignments.docs){
        const a=L.expectAssignment(item.data(),item.id,inst);
        if(a.lessonId!==doc.id)throw Error('unit_activity_integrity_failed');
        await T.verifyEvent(tx,ac.audit,item.id,a);
        if(a.status==='published')publishedAssignments++;
      }
      for(const item of quizzes.docs){
        const z=Q.expectQuiz(item.data(),item.id,inst);
        if(z.lessonId!==doc.id)throw Error('unit_activity_integrity_failed');
        await P.checkReceipt(tx,qc.audit,item.id,z);
        if(z.status==='published')publishedQuizzes++;
      }
      items.push({lessonId:doc.id,sequence:lesson.sequence,
        publishedAssignments,publishedQuizzes,durationSeconds:lesson.durationSeconds});
    }
    return {courseId,courseRevision:anc.course.revision,unitId,items,
      summary:{publishedLessons:items.length,
        publishedAssignments:items.reduce((n,r)=>n+r.publishedAssignments,0),
        publishedQuizzes:items.reduce((n,r)=>n+r.publishedQuizzes,0),
        plannedSeconds:items.reduce((n,r)=>n+r.durationSeconds,0)},
      hasMore:scan.size>CATALOG_PAGE,nextCursor:scan.size>CATALOG_PAGE?docs.at(-1).id:null,
      scope:'verified_published_unit_workload_page_not_student_results'};
  });
}
module.exports={runUnitEvidence,runUnitCatalogAnalytics,PAGE,CATALOG_PAGE,validate};
