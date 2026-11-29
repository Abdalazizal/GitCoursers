'use strict';
const InstitutionPolicy=require('./academy_institution_participation_policy.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Availability=require('./academy_unit_availability_logic.cjs');
const Q=require('./academy_practice_quizzes_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const {assertPublishedParent}=require('./academy_workflow_logic.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Department=require('./academy_department_enterprise_transaction.cjs');
const Policy=require('./academy_foundation_policy.cjs');
const {PAGE,digestLessonActivity,pageResponse}=require('./academy_course_progress_logic.cjs');
async function courseAncestry(tx,root,inst,courseId){
  const catalog=root.collection('academy_catalog');
  let id=L.identifier(courseId),child=null;
  const rows=[];
  for(const type of ['course','program','track','discipline','field']){
    const snap=await tx.get(catalog.doc(id)),row=snap.exists?snap.data():null;
    if(!row||row.recordId!==id||row.type!==type||row.institutionId!==inst||
      row.status!=='published')throw new Error('course_ancestor_not_published');
    if(child)assertPublishedParent(child.type,row,inst,id);
    rows.push(row);child=row;
    if(type!=='field')id=L.identifier(row.parentId);
  }
  const [course,program,track,discipline,field]=rows;
  const departmentId=L.identifier(discipline.departmentId);
  const snap=await tx.get(catalog.doc(departmentId));
  const department=snap.exists?snap.data():null;
  if(!department||department.type!=='department'||
    department.recordId!==departmentId||department.institutionId!==inst||
    department.status!=='published'||department.parentId!==field.recordId)
    throw new Error('course_department_required');
  if(!Array.isArray(course.outline)||course.outline.length>100||
    new Set(course.outline.map(u=>u.id)).size!==course.outline.length)
    throw new Error('course_outline_integrity_failed');
  return {course,program,track,discipline,field,department};
}
async function staffAccess(tx,ctx,auth,anc){
  const role=L.member(auth,ctx.root.id,['teacher','admin']);
  if(role==='teacher'){
    if(anc.course.lastEditorUid!==auth.uid)throw new Error('permission_denied');
  }else{
    const ref=ctx.root.collection('academy_department_access').doc(
      Department.accessKey(anc.department.recordId,auth.uid));
    const snap=await tx.get(ref);
    D.assertAccess(auth,snap.exists?snap.data():null,
      anc.department.recordId,'view');
  }
}
async function readActivities(tx,ctx,quizCtx,lesson,student,cohortId,proof){
  const assignmentDocs=await tx.get(ctx.assignments.where('lessonId','==',lesson.recordId).limit(41));
  const quizDocs=await tx.get(quizCtx.quizzes.where('lessonId','==',lesson.recordId).limit(26));
  if(assignmentDocs.size>40||quizDocs.size>25)throw new Error('course_lesson_activity_limit');
  const assignments=[],quizzes=[];
  for(const doc of assignmentDocs.docs){
    const row=L.expectAssignment(doc.data(),doc.id,ctx.root.id);
    if(row.lessonId!==lesson.recordId)throw new Error('training_assignment_integrity_failed');
    await T.verifyEvent(tx,ctx.audit,doc.id,row);
    if(row.status!=='published')continue;
    if(!student){assignments.push({id:doc.id,title:row.title,status:'not_started',attempts:0});continue;}
    const answer=(await T.submissionRow(tx,ctx,doc.id,student.uid)).row;
    const current=answer&&answer.cohortId===cohortId&&
      answer.enrollmentRecordId===proof.enrollmentRecordId?answer:null;
    if(current&&!['submitted','returned','reviewed'].includes(current.status))
      throw new Error('training_submission_integrity_failed');
    assignments.push({id:doc.id,title:row.title,status:current?.status||'not_started',
      attempts:current?.attempts||0,dueOn:row.dueOn});
  }
  for(const doc of quizDocs.docs){
    const row=Q.expectQuiz(doc.data(),doc.id,ctx.root.id);
    if(row.lessonId!==lesson.recordId)throw new Error('quiz_integrity_failed');
    await P.checkReceipt(tx,quizCtx.audit,doc.id,row);
    if(row.status!=='published')continue;
    if(!student){quizzes.push({id:doc.id,title:row.title,status:'not_started',attempts:0,bestPercentage:0});continue;}
    const attempt=(await P.attemptRow(tx,quizCtx,doc.id,student.uid)).row;
    const current=attempt&&attempt.cohortId===cohortId&&
      attempt.enrollmentRecordId===proof.enrollmentRecordId?attempt:null;
    quizzes.push({id:doc.id,title:row.title,status:current?'attempted':'not_started',
      attempts:current?.count||0,bestPercentage:current?.bestPercentage||0,dueOn:row.dueOn});
  }
  return {assignments,quizzes};
}
async function runCourseProgress({db,auth,input}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>1300||input.action!=='page'||
    !['student','staff'].includes(input.mode))throw new Error('invalid_course_progress_request');
  const inst=L.identifier(input.institutionId,L.INST);
  const courseId=L.identifier(input.courseId);
  const cursor=input.cursor==null?null:L.identifier(input.cursor);
  const role=L.member(auth,inst);
  if((input.mode==='student'&&role!=='student')||
    (input.mode==='staff'&&role==='student'))throw new Error('permission_denied');
  const cohortId=input.mode==='student'?L.identifier(input.cohortId):null;
  const ctx=T.context(db,inst),quizCtx=P.context(db,inst);
  return db.runTransaction(async tx=>{
    const anc=await courseAncestry(tx,ctx.root,inst,courseId);
    const verification=cohortId?await T.learner(tx,ctx,auth,anc,cohortId):null;
    if(!verification)await staffAccess(tx,ctx,auth,anc);
    let query=ctx.root.collection('academy_catalog')
      .where('parentId','==',courseId).where('type','==','lesson')
      .where('status','==','published').orderBy('__name__');
    if(cursor)query=query.startAfter(cursor);
    const page=await tx.get(query.limit(PAGE+1));
    if(page.size>PAGE+1)throw new Error('course_progress_page_limit');
    const docs=page.docs.slice(0,PAGE),lessons=[];
    const units=new Set(anc.course.outline.map(x=>x.id));
    for(const doc of docs){
      const lesson=doc.data();
      if(!lesson||lesson.recordId!==doc.id||lesson.type!=='lesson'||
        lesson.parentId!==courseId||lesson.status!=='published'||
        lesson.institutionId!==inst||!units.has(lesson.unitId))
        throw new Error('course_lesson_integrity_failed');
      assertPublishedParent('lesson',anc.course,inst,courseId);
      if(role==='student'&&(!require('./academy_lesson_access_logic.cjs').isAvailable(lesson,anc.course)||
        !await require('./academy_unit_prerequisites.cjs').unitIsUnlocked(
          tx,ctx.root,anc.course,lesson.unitId,auth.uid,cohortId,verification.proof)||
        !(await require('./academy_prerequisite_access.cjs').evaluateTarget(
          tx,ctx.root,anc.course,'lesson',lesson.recordId,auth.uid,cohortId,verification.proof)).allowed))continue;
      const {assignments,quizzes}=await readActivities(tx,ctx,quizCtx,lesson,
        verification?auth:null,cohortId,verification?.proof);
      lessons.push(digestLessonActivity(lesson,assignments,quizzes,role));
    }
    const hasMore=page.size>PAGE;
    const response=pageResponse({course:anc.course,lessons,hasMore,
      nextCursor:hasMore?docs.at(-1).id:null,mode:input.mode,cohortId});
    // Opt-in preserves the existing v6.149 response contract.
    if(role==='student'&&input.recognitionPolicyVersion===1){
      const policy=await InstitutionPolicy.readEffective(tx,db,ctx.root);
      const {staleMinutes,...studentPolicy}=policy;
      response.recognitionPolicy=studentPolicy;
      response.configuredRecognition=Policy.recognition(response.pageMetrics,policy);
    }
    return response;
  });
}
module.exports={runCourseProgress,courseAncestry,staffAccess};
