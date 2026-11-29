'use strict';
/** V6.52: audited, whole-roster, one-enrollment-one-vote criterion-gap accumulator.
 * Numbers never represent official exam grades, and never leak partial scans.
 */
const {createHash}=require('node:crypto');
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const MAX_MEMBERS=10000,MAX_PAGES=MAX_MEMBERS+1,TTL_MS=7*24*3600*1000;
const GUARDS=['courseRevision','catalogEpoch','completionEpoch','enrollmentEpoch',
  'admissionEpoch','activeCount','cohortRevision','termId','termRevision'];
const n=(v,min=0,max=MAX_MEMBERS)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
function key(inst,course,skill,cohort,uid){
  [inst,course,skill,cohort,uid].forEach(G.id);
  return 'cg_'+createHash('sha256').update(JSON.stringify([inst,course,skill,cohort,uid]))
    .digest('hex').slice(0,48);
}
function epochKey(course,skill,cohort){
  [course,skill,cohort].forEach(G.id);
  return 'ge_'+createHash('sha256').update(JSON.stringify([course,skill,cohort]))
    .digest('hex').slice(0,48);
}
function empty(criteria){
  if(!Array.isArray(criteria)||criteria.length<1||criteria.length>6||
    new Set(criteria.map(c=>c.id)).size!==criteria.length)throw Error('invalid_gap_criteria');
  return criteria.map(c=>({criterionId:G.id(c.id),title:c.title,weight:c.weight,
    assessed:0,belowThreshold:0,scoreSum:0}));
}
function apply(state,assessment,threshold){
  if(!n(threshold,1,100))throw Error('invalid_gap_threshold');
  if(!assessment)return {assessed:state.assessed,criteria:state.criteria};
  if(assessment.status!=='approved'||!Array.isArray(assessment.criteria)||
    assessment.criteria.length!==state.criteria.length||
    new Set(assessment.criteria.map(x=>x.criterionId)).size!==state.criteria.length)
    throw Error('gap_rubric_integrity_failed');
  const result=state.criteria.map(c=>{
    const found=assessment.criteria.find(x=>x.criterionId===c.criterionId);
    if(!found||!n(found.score,0,100)||found.weight!==c.weight)
      throw Error('gap_rubric_integrity_failed');
    return {...c,assessed:c.assessed+1,belowThreshold:c.belowThreshold+Number(found.score<threshold),
      scoreSum:c.scoreSum+found.score};
  });
  return {assessed:state.assessed+1,criteria:result};
}
function validate(row,id,inst,course,skill,cohort,uid){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.courseId!==course||
    row.competencyId!==skill||row.cohortId!==cohort||row.actorUid!==uid||
    !['scanning','completed'].includes(row.status)||!n(row.revision,1,10000000)||
    !n(row.threshold,1,100)||!n(row.rubricEpoch,0,100000000)||
    !n(row.competencyRevision,1,100000000)||!(/^[a-f0-9]{64}$/).test(row.skillDigest||'')||
    !n(row.activeCount)||!n(row.processed)||!n(row.eligible)||
    !n(row.excludedUnadmitted)||row.processed!==row.eligible+row.excludedUnadmitted||
    !n(row.assessed,0,row.eligible)||row.processed>row.activeCount||!n(row.pages,0,MAX_PAGES)||
    !n(row.expiresAt,1,Number.MAX_SAFE_INTEGER)||
    (row.cursor!==null&&!/^[a-f0-9]{64}$/.test(row.cursor||''))||
    !Array.isArray(row.criteria)||row.criteria.length<1||row.criteria.length>6||
    new Set(row.criteria.map(x=>x.criterionId)).size!==row.criteria.length||
    row.criteria.some(x=>!/^[A-Za-z0-9_-]{1,120}$/.test(x.criterionId||'')||typeof x.title!=='string'||
      !n(x.weight,1,100)||!n(x.assessed,0,row.assessed)||x.assessed!==row.assessed||
      !n(x.belowThreshold,0,x.assessed)||!n(x.scoreSum,0,x.assessed*100))||
    (row.backgroundEnabled!==undefined&&typeof row.backgroundEnabled!=='boolean')||
    (row.backgroundError!==undefined&&(typeof row.backgroundError!=='string'||
      row.backgroundError.length>100))||
    GUARDS.some(k=>row[k]===undefined)||
    (row.status==='completed'&&(row.processed!==row.activeCount||!row.completedAtUtc))||
    (row.status==='scanning'&&row.completedAtUtc!==null))
    throw Error('cohort_gap_scan_integrity_failed');
  return row;
}
function matches(row,guards,epoch,skill){
  return !!row&&row.rubricEpoch===epoch&&row.competencyRevision===skill.revision&&
    row.skillDigest===G.digest(skill)&&GUARDS.every(k=>row[k]===guards[k]);
}
function pct(a,b){return b>0?Math.round(a*10000/b)/100:null;}
function publicState(row,current){
  if(!row)return null;
  const done=row.status==='completed'&&current;
  const visible=done&&row.eligible>=5&&row.assessed>=5;
  return {status:row.status,revision:row.revision,complete:done,stale:!current,
    threshold:row.threshold,processed:row.processed,expectedActiveCount:row.activeCount,
    backgroundEnabled:row.backgroundEnabled===true,backgroundError:row.backgroundError||'',
    eligible:done&&row.eligible>=5?row.eligible:null,
    excludedUnadmitted:done&&row.eligible>=5?row.excludedUnadmitted:null,
    assessed:visible?row.assessed:null,missingRubric:visible?row.eligible-row.assessed:null,
    coverageRatePercent:visible?pct(row.assessed,row.eligible):null,
    criteria:row.criteria.map(c=>({criterionId:c.criterionId,title:c.title,weight:c.weight,
      assessed:visible?c.assessed:null,belowThreshold:visible?c.belowThreshold:null,
      meanScore:visible?Math.round(c.scoreSum/c.assessed):null,
      gapRatePercent:visible?pct(c.belowThreshold,c.assessed):null,
      privacySuppressed:!visible})),privacySuppressed:done&&!visible,
    completedAtUtc:done?row.completedAtUtc:null,officialGrades:false,
    scope:'all_verified_active_admitted_unique_cohort_students_latest_approved_formative_rubric_only'};
}
function csv(row,current){
  const report=publicState(row,current);
  if(!report?.complete||report.privacySuppressed)
    throw Error('cohort_gap_report_not_publishable');
  const escape=require('./safe_csv.cjs').cell;
  const data=[['المعيار','الوزن','عدد تقييمات Rubric','أقل من الحد','متوسط المعيار','نسبة الفجوة','حد الإتقان'],
    ...report.criteria.map(x=>[x.title,x.weight,x.assessed,x.belowThreshold,
      x.meanScore,x.gapRatePercent,report.threshold])];
  return '\ufeff'+data.map(r=>r.map(escape).join(',')).join('\r\n');
}
module.exports={key,epochKey,empty,apply,validate,matches,publicState,csv,
  MAX_MEMBERS,MAX_PAGES,TTL_MS,GUARDS};
