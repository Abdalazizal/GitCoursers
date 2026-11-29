'use strict';
/** V6.51: reviewed, receipt-backed per-criterion assignment/question links.
 * The mapping describes curricular alignment, never produces an official grade.
 */
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const Skill=require('./academy_competencies_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const R=require('./academy_competency_rubric_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Exam=require('./academy_exam_eligibility.cjs');
const MAX_PAGE=20;
function checked(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>9000)
    throw Error('invalid_criterion_links_request');
  const valid=['criterionLinksGet','criterionLinksSave','criterionLinksSubmit',
    'criterionLinksPublish','criterionLinksReject','criterionGaps','criterionExamCoverage'];
  if(!valid.includes(input.action))throw Error('invalid_criterion_links_action');
  return input;
}
function payload(skill,rows){
  if(!Array.isArray(rows)||rows.length!==skill.rubric.length||rows.length>6||
    new Set(rows.map(r=>r?.criterionId)).size!==rows.length)
    throw Error('invalid_criterion_links');
  return skill.rubric.map(c=>{
    const raw=rows.find(r=>r.criterionId===c.id);
    if(!raw||Object.keys(raw).some(k=>!['criterionId','assignmentIds','questionIds','examQuestionRefs'].includes(k)))
      throw Error('invalid_criterion_links');
    function ids(v,max){
      if(!Array.isArray(v)||v.length>max||new Set(v).size!==v.length)
        throw Error('invalid_criterion_links');
      return v.map(G.id);
    }
    const examQuestionRefs=raw.examQuestionRefs??[];
    if(!Array.isArray(examQuestionRefs)||examQuestionRefs.length>6)
      throw Error('invalid_exam_question_references');
    const refs=examQuestionRefs.map(r=>{
      if(!r||typeof r!=='object'||Array.isArray(r)||
        Object.keys(r).some(k=>!['examId','examRevision','questionId'].includes(k))||
        !Number.isSafeInteger(r.examRevision)||r.examRevision<1)
        throw Error('invalid_exam_question_references');
      return {examId:G.id(r.examId),examRevision:r.examRevision,questionId:G.id(r.questionId)};
    });
    if(new Set(refs.map(r=>`${r.examId}:${r.examRevision}:${r.questionId}`)).size!==refs.length)
      throw Error('invalid_exam_question_references');
    const questionIds=ids(raw.questionIds,20);
    if(refs.some(r=>!questionIds.includes(r.questionId)))
      throw Error('exam_question_must_match_criterion_bank');
    return {criterionId:c.id,assignmentIds:ids(raw.assignmentIds,12),
      questionIds,...(refs.length?{examQuestionRefs:refs}:{})};
  });
}
function collection(root){return {rows:root.collection('academy_competency_criterion_links'),
  audit:root.collection('academy_competency_criterion_links_audit')};}
async function verified(tx,c,id,inst,course,skill){
  const s=await tx.get(c.rows.doc(id));if(!s.exists)return null;
  const row=s.data();
  if(row.recordId!==id||row.institutionId!==inst||row.courseId!==course||
    row.competencyId!==skill||!['draft','submitted','published','rejected'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||!Array.isArray(row.links))
    throw Error('criterion_links_integrity_failed');
  const receipt=await tx.get(c.audit.doc(`${id}_r${row.revision}`));
  if(!receipt.exists||receipt.data()?.digest!==G.digest(row)||
    receipt.data()?.revision!==row.revision)throw Error('criterion_links_audit_failed');
  return row;
}
function store(tx,c,row,stamp,auth,action,old){
  if(old)tx.set(c.rows.doc(row.recordId),{...row,createdAt:old.createdAt,updatedAt:stamp()});
  else tx.create(c.rows.doc(row.recordId),{...row,createdAt:stamp(),updatedAt:stamp()});
  tx.create(c.audit.doc(`${row.recordId}_r${row.revision}`),{recordId:row.recordId,
    revision:row.revision,digest:G.digest(row),actorUid:auth.uid,action,at:stamp()});
}
async function references(tx,root,anc,skill,links){
  const assignments=new Map(),questions=new Map();
  for(const v of links)for(const id of v.assignmentIds){
    if(assignments.has(id))continue;
    const s=await tx.get(root.collection('academy_training_assignments').doc(id));
    const row=s.exists?s.data():null;
    if(!row||row.assignmentId!==id||row.institutionId!==root.id||
      row.status!=='published'||!skill.lessonIds.includes(row.lessonId))
      throw Error('criterion_assignment_not_published_in_course');
    const audit=await tx.get(root.collection('academy_training_assignment_audit')
      .doc(`${id}_r${row.revision}`));
    // Exact audit collection is set by training module (check below).
    if(!audit.exists||audit.data()?.digest!==L.digest(row))
      throw Error('criterion_assignment_audit_failed');
    assignments.set(id,row);
  }
  for(const v of links)for(const id of v.questionIds){
    if(questions.has(id))continue;
    const refId=`qb_${anc.department.recordId}~${id}`;
    const doc=await tx.get(root.collection('academy_exam_question_bank').doc(refId));
    const row=doc.exists?doc.data():null;
    if(!row||row.departmentId!==anc.department.recordId||
      row.institutionId!==root.id||row.status!=='active'||row.question?.id!==id||
      !Number.isSafeInteger(row.revision))throw Error('criterion_question_not_active_in_department');
    const receipt=await tx.get(root.collection('academy_exam_question_bank_audit')
      .doc(`${refId}_r${row.revision}`));
    if(!receipt.exists||receipt.data()?.digest!==D.digestState(row))
      throw Error('criterion_question_audit_failed');
    questions.set(id,row);
  }
  const exams=new Map();
  for(const v of links)for(const ref of v.examQuestionRefs||[]){
    if(!questions.has(ref.questionId))throw Error('exam_question_must_match_criterion_bank');
    let exam=exams.get(ref.examId);
    if(!exam){
      exam=await Exam.readExam({tx,root,examId:ref.examId,institutionId:root.id});
      if(exam.departmentId!==anc.department.recordId||exam.courseId!==anc.track.recordId)
        throw Error('criterion_exam_scope_mismatch');
      exams.set(ref.examId,exam);
    }
    if(exam.revision!==ref.examRevision)throw Error('criterion_exam_revision_changed');
    const found=exam.questions.find(x=>x.id===ref.questionId);
    if(!found||JSON.stringify(found)!==JSON.stringify(questions.get(ref.questionId).question))
      throw Error('criterion_exam_question_snapshot_mismatch');
  }
  return {verifiedAssignments:assignments.size,verifiedQuestions:questions.size,
    verifiedExams:exams.size};
}
function gaps(assessments,criteria,threshold){
  if(!Number.isSafeInteger(threshold)||threshold<1||threshold>100)
    throw Error('invalid_criterion_gap_threshold');
  const approved=assessments.filter(r=>r.status==='approved');
  const canShow=approved.length>=5;
  return criteria.map(c=>{
    const marks=approved.map(a=>a.criteria.find(x=>x.criterionId===c.id)?.score)
      .filter(n=>Number.isSafeInteger(n)&&n>=0&&n<=100);
    const visible=canShow&&marks.length>=5;
    return {criterionId:c.id,title:c.title,weight:c.weight,
      assessed:visible?marks.length:null,belowThreshold:visible?marks.filter(x=>x<threshold).length:null,
      meanScore:visible?Math.round(marks.reduce((a,b)=>a+b,0)/marks.length):null,
      gapRatePercent:visible?Math.round(10000*marks.filter(x=>x<threshold).length/marks.length)/100:null,
      privacySuppressed:!visible};
  });
}
async function run({db,input,auth,serverTimestamp=()=>null}){
  checked(input);
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId),
    skillId=G.id(input.competencyId),role=L.member(auth,inst),action=input.action;
  if(role==='student')throw Error('permission_denied');
  const root=db.collection('institutions').doc(inst),c=collection(root);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    await Cohort.permission(tx,root,anc,auth,
      action==='criterionLinksPublish'||action==='criterionLinksReject'?'approve':
      action==='criterionLinksSave'||action==='criterionLinksSubmit'?'edit':'view');
    const skill=await Skill.record(tx,Skill.context(db,inst),skillId,inst,courseId);
    if(!skill||skill.status!=='published')throw Error('competency_not_published');
    const prior=await verified(tx,c,skillId,inst,courseId,skillId);
    if(action==='criterionExamCoverage'){
      const examId=G.id(input.examId),cohortId=G.id(input.cohortId);
      const exam=await Exam.readExam({tx,root,examId,institutionId:inst});
      if(exam.departmentId!==anc.department.recordId||
        exam.courseId!==anc.track.recordId||exam.cohortId!==cohortId)
        throw Error('criterion_exam_scope_mismatch');
      if(!prior||prior.status!=='published'||prior.competencyRevision!==skill.revision)
        throw Error('criterion_links_not_published');
      const coverage=skill.rubric.map(c=>{
        const entry=prior.links.find(x=>x.criterionId===c.id);
        if(!entry)throw Error('criterion_links_integrity_failed');
        const refs=entry.examQuestionRefs||[];
        const matched=refs.filter(ref=>ref.examId===examId&&
          ref.examRevision===exam.revision&&exam.questions.some(q=>q.id===ref.questionId));
        return {criterionId:c.id,title:c.title,examQuestionIds:matched.map(r=>r.questionId),
          verifiedPublishedExamCount:matched.length,
          hasCurrentExamMapping:matched.length>0};
      });
      // Recheck exact bank-question snapshot, approved exam receipt and exam revision.
      await references(tx,root,anc,skill,prior.links);
      return {examId,examRevision:exam.revision,cohortId,criteria:coverage,
        status:'verified',officialGrades:false,
        scope:'independently_reviewed_published_exam_question_snapshot_alignment_not_student_grade'};
    }
    if(action==='criterionGaps'){
      const cohortId=G.id(input.cohortId),cursor=input.cursor==null?null:G.id(input.cursor),
        threshold=input.threshold??skill.passingScore;
      let q=root.collection('academy_competency_rubric_assessments')
        .where('courseId','==',courseId).where('competencyId','==',skillId)
        .where('cohortId','==',cohortId).orderBy('__name__');
      if(cursor)q=q.startAfter(cursor);
      const page=await tx.get(q.limit(MAX_PAGE+1)),rows=[];
      for(const item of page.docs.slice(0,MAX_PAGE)){
        const r=await R.assessment(tx,R.collections(root),item.id,inst,courseId);
        if(r.cohortId!==cohortId||r.competencyId!==skillId)
          throw Error('criterion_gap_scope_mismatch');
        if(role==='teacher'&&r.teacherUid!==auth.uid)continue;
        rows.push(r);
      }
      return {criteria:gaps(rows,skill.rubric,threshold),visiblePageSize:rows.length,
        approvedInPage:rows.filter(r=>r.status==='approved').length,
        hasMore:page.size>MAX_PAGE,nextCursor:page.size>MAX_PAGE?page.docs[MAX_PAGE-1].id:null,
        scope:'reviewed_formative_rubric_page_only_not_full_cohort_or_official',officialGrades:false};
    }
    if(action==='criterionLinksGet')return {item:prior&&{
      links:prior.links,status:prior.status,revision:prior.revision,
      competencyRevision:prior.competencyRevision},scope:'curricular_alignment_not_grade'};
    if(role==='teacher'&&!['criterionLinksSave','criterionLinksSubmit'].includes(action))
      throw Error('permission_denied');
    L.revision(input.expectedRevision,prior?.revision||0);
    let next;
    if(action==='criterionLinksSave'){
      if(prior&&(!['draft','rejected'].includes(prior.status)||prior.ownerUid!==auth.uid))
        throw Error('criterion_links_locked');
      const links=payload(skill,input.links);
      await references(tx,root,anc,skill,links);
      next={recordId:skillId,institutionId:inst,courseId,competencyId:skillId,
        competencyRevision:skill.revision,links,status:'draft',ownerUid:auth.uid,
        reviewerUid:null,revision:(prior?.revision||0)+1};
    }else{
      if(!prior||prior.competencyRevision!==skill.revision)throw Error('criterion_links_stale');
      await references(tx,root,anc,skill,prior.links);
      if(action==='criterionLinksSubmit'){
        if(role!=='teacher'||prior.ownerUid!==auth.uid||!['draft','rejected'].includes(prior.status))
          throw Error('criterion_links_transition_denied');
        next={...prior,status:'submitted',revision:prior.revision+1};
      }else{
        if(role!=='admin'||prior.status!=='submitted'||prior.ownerUid===auth.uid)
          throw Error('separation_of_duties');
        if(action==='criterionLinksPublish'&&prior.links.some(link=>
          link.assignmentIds.length+link.questionIds.length+(link.examQuestionRefs?.length||0)===0))
          throw Error('criterion_mapping_incomplete');
        if(action==='criterionLinksReject'&&
          (typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>400))
          throw Error('criterion_links_rejection_reason_required');
        next={...prior,status:action==='criterionLinksPublish'?'published':'rejected',
          reviewerUid:auth.uid,revision:prior.revision+1,
          ...(action==='criterionLinksReject'?{reviewReason:input.reason.trim()}:{} )};
      }
    }
    store(tx,c,next,serverTimestamp,auth,action,prior);
    return {status:next.status,revision:next.revision,scope:'reviewed_criterion_alignment_not_official_grade'};
  });
}
module.exports={payload,gaps,run,references,verified};
