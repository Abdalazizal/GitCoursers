'use strict';
/** Independently reviewed, human-assessed rubric evidence. Not an official grade. */
const crypto=require('node:crypto');
const G=require('./academy_competencies_logic.cjs');
const E=require('./academy_competency_evidence_logic.cjs');
const STATUSES=new Set(['draft','submitted','approved','rejected']);
function key(skillId,cohortId,studentUid,cycle){
  [skillId,cohortId,studentUid].forEach(G.id);
  if(!Number.isSafeInteger(cycle)||cycle<1||cycle>10)throw Error('invalid_rubric_cycle');
  return 'ra_'+crypto.createHash('sha256').update(JSON.stringify([skillId,cohortId,studentUid,cycle])).digest('hex').slice(0,40);
}
function scores(profile,input){
  if(!Array.isArray(input)||input.length!==profile.rubric.length||
     new Set(input.map(x=>x?.criterionId)).size!==input.length)
    throw Error('invalid_rubric_assessment');
  return profile.rubric.map(criterion=>{
    const x=input.find(s=>s?.criterionId===criterion.id);
    if(!x||!Number.isSafeInteger(x.score)||x.score<0||x.score>100||
       !profile.quizIds.includes(x.evidenceQuizId)||typeof x.feedback!=='string'||
       x.feedback.trim().length<12||x.feedback.length>700||/[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(x.feedback))
      throw Error('invalid_rubric_assessment');
    if(x.evidenceId!==undefined&&x.evidenceId!==null&&x.evidenceId!==''&&
       !E.EVIDENCE.test(x.evidenceId))throw Error('invalid_rubric_evidence_reference');
    return {criterionId:criterion.id,score:x.score,
      evidenceQuizId:x.evidenceQuizId,
      ...(x.evidenceId?{evidenceId:x.evidenceId}:{}),
      feedback:x.feedback.trim(),weight:criterion.weight};
  });
}
function weighted(rows){return Math.round(rows.reduce((sum,r)=>sum+r.score*r.weight,0)/100);}
function expect(row,id,inst,courseId){
  if(!row||row.assessmentId!==id||row.institutionId!==inst||row.courseId!==courseId||
    !STATUSES.has(row.status)||!Number.isSafeInteger(row.revision)||row.revision<1||
    row.assessmentId!==key(row.competencyId,row.cohortId,row.studentUid,row.cycle)||
    !Array.isArray(row.criteria)||row.criteria.length<1||!Number.isSafeInteger(row.score))
    throw Error('rubric_assessment_integrity_failed');
  return row;
}
function digest(row){return G.digest(row);}
function publicRow(row,staff){return {assessmentId:row.assessmentId,competencyId:row.competencyId,
  cohortId:row.cohortId,cycle:row.cycle,
  ...(staff?{studentUid:row.studentUid}:{}),
  status:row.status,revision:row.revision,score:row.status==='approved'?row.score:null,
  criteria:row.status==='approved'||staff?row.criteria:[],
  feedback:row.status==='approved'||staff?row.feedback:null,
  ...(staff?{reviewerUid:row.reviewerUid||null}:{}),
  scope:'manually_reviewed_formative_rubric_not_official_grade_or_certificate'};}
function pageSummary(rows){
  const approved=rows.filter(r=>r.status==='approved');
  return {pageCount:rows.length,approved:approved.length,
    pending:rows.filter(r=>r.status==='submitted').length,
    rejected:rows.filter(r=>r.status==='rejected').length,
    // Small sample suppression: this is NOT an all-enrollment rate.
    pageMeanApprovedScore:approved.length>=5?
      Math.round(approved.reduce((n,r)=>n+r.score,0)/approved.length):null,
    scope:'visible_assessments_page_not_enrollment_denominator'};
}
function csvPage(rows){
  const esc=require('./safe_csv.cjs').cell;
  const data=[['المهارة','الشعبة','الحالة','دورة التقييم','الدرجة المعتمدة','المراجعة']];
  for(const r of rows)data.push([r.competencyId,r.cohortId,r.status,r.cycle,
    r.status==='approved'?r.score:'',r.revision]);
  return '\ufeff'+data.map(r=>r.map(esc).join(',')).join('\r\n');
}
module.exports={key,scores,weighted,expect,digest,publicRow,pageSummary,csvPage};
