'use strict';
/** Course-specific skills and competencies. Formative evidence is not an official grade. */
const {createHash}=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const STATES=new Set(['draft','submitted','published','rejected','retired']);
function id(value){if(typeof value!=='string'||!ID.test(value))throw Error('invalid_identifier');return value;}
function t(value,max,min=1){if(typeof value!=='string'||value.trim().length<min||value.length>max||/[\x00-\x1f]/.test(value))throw Error('invalid_competency_profile');return value.trim();}
function uniqueIds(value,max){if(!Array.isArray(value)||value.length>max||value.some(v=>typeof v!=='string'||!ID.test(v))||new Set(value).size!==value.length)throw Error('invalid_competency_profile');return [...value];}
function profile(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>14500)throw Error('invalid_competency_profile');
  const type=input.kind,domain=t(input.domain,90),title=t(input.title,160,3),
    description=t(input.description||'',2400,0);
  if(!['skill','competency'].includes(type))throw Error('invalid_competency_profile');
  const outcomes=input.outcomes??[],criteria=input.rubric??[],levels=input.levels??[];
  if(!Array.isArray(outcomes)||outcomes.length<1||outcomes.length>8||
      !Array.isArray(criteria)||criteria.length<1||criteria.length>6||
      !Array.isArray(levels)||levels.length<1||levels.length>5)throw Error('invalid_competency_profile');
  const normCriteria=criteria.map(c=>{
    if(!c||typeof c!=='object'||Array.isArray(c)||!Number.isSafeInteger(c.weight)||c.weight<1||c.weight>100)throw Error('invalid_competency_profile');
    return {id:id(c.id),title:t(c.title,100),description:t(c.description||'',360,0),weight:c.weight};
  });
  if(new Set(normCriteria.map(c=>c.id)).size!==normCriteria.length||
     normCriteria.reduce((n,c)=>n+c.weight,0)!==100)throw Error('invalid_rubric_weights');
  const normLevels=levels.map(l=>{
    if(!l||typeof l!=='object'||!Number.isSafeInteger(l.threshold)||l.threshold<1||l.threshold>100)throw Error('invalid_competency_profile');
    return {title:t(l.title,70),threshold:l.threshold};
  });
  if(normLevels.some((l,i)=>i>0&&l.threshold<=normLevels[i-1].threshold)||
      normLevels.at(-1).threshold!==100)throw Error('invalid_mastery_levels');
  const lessons=uniqueIds(input.lessonIds??[],12),quizzes=uniqueIds(input.quizIds??[],6),prereqs=uniqueIds(input.prerequisiteIds??[],8);
  const minimumEvidence=input.minimumEvidence??1,passingScore=input.passingScore??70;
  if(!Number.isSafeInteger(minimumEvidence)||minimumEvidence<1||minimumEvidence>6||
      !Number.isSafeInteger(passingScore)||passingScore<1||passingScore>100)throw Error('invalid_competency_evidence_policy');
  return {kind:type,domain,title,description,outcomes:outcomes.map(o=>t(o,250)),rubric:normCriteria,
    levels:normLevels,lessonIds:lessons,quizIds:quizzes,prerequisiteIds:prereqs,
    minimumEvidence,passingScore};
}
function stable(value){
  if(Array.isArray(value))return value.map(stable);
  if(value&&typeof value==='object')return Object.fromEntries(Object.keys(value)
    .filter(k=>value[k]!==undefined).sort().map(k=>[k,stable(value[k])]));
  return value;
}
function digest(row){const {createdAt,updatedAt,...domain}=row;
  return createHash('sha256').update(JSON.stringify(stable(domain))).digest('hex');}

function expect(row,idValue,inst,course){if(!row||row.competencyId!==idValue||row.institutionId!==inst||row.courseId!==course||
  !STATES.has(row.status)||!Number.isSafeInteger(row.revision)||row.revision<1||
  typeof row.ownerUid!=='string'||!row.ownerUid||!row.title)throw Error('competency_integrity_failed');return row;}
function summary(row){return {id:row.competencyId,kind:row.kind,domain:row.domain,title:row.title,
  description:row.description,outcomes:row.outcomes,rubric:row.rubric,levels:row.levels,
  lessonIds:row.lessonIds,quizIds:row.quizIds,prerequisiteIds:row.prerequisiteIds,
  minimumEvidence:row.minimumEvidence,passingScore:row.passingScore,status:row.status,
  revision:row.revision,ownerUid:row.ownerUid,reviewerUid:row.reviewerUid||null,
  retirementPendingByUid:row.retirementPendingByUid||null};}
/** Use verified best practice quiz percentages; never count absent attempts as zero. */
function mastery(row,verifiedScores){
  if(row.status!=='published')throw Error('competency_not_published');
  if(!Array.isArray(verifiedScores)||verifiedScores.some(v=>
    !v||!row.quizIds.includes(v.quizId)||!Number.isSafeInteger(v.bestPercentage)||
    v.bestPercentage<0||v.bestPercentage>100)||
    new Set(verifiedScores.map(v=>v.quizId)).size!==verifiedScores.length)
    throw Error('competency_evidence_invalid');
  const present=verifiedScores.length,complete=present>=row.minimumEvidence;
  const score=complete?Math.round(verifiedScores.reduce((s,v)=>s+v.bestPercentage,0)/present):null;
  const level=complete?[...row.levels].reverse().find(l=>score>=l.threshold)?.title||'قبل المستوى الأول':null;
  return {skillId:row.competencyId,attemptedQuizCount:present,
    requiredQuizCount:row.minimumEvidence,score,level,
    mastered:complete&&score>=row.passingScore,complete,
    scope:'verified_formative_quiz_attempts_only_not_official_grades_or_certificates'};
}
/** CSV is a staff page export, never a cohort-wide or all-course claim. */
function csv(items){
  const cell=require('./safe_csv.cjs').cell;
  const rows=[['المعرف','النوع','المجال','العنوان','الحالة','عدد الدروس',
    'عدد الاختبارات','الحد التدريبي','المراجعة']];
  for(const x of items)rows.push([x.id,x.kind,x.domain,x.title,x.status,
    x.lessonIds.length,x.quizIds.length,x.passingScore,x.revision]);
  return '\ufeff'+rows.map(row=>row.map(cell).join(',')).join('\r\n');
}
module.exports={id,profile,digest,expect,summary,mastery,csv};
