'use strict';
/** V6.54 whole-roster prerequisite audit. Partial results are never outcome reports. */
const {createHash}=require('node:crypto');
const MAX_MEMBERS=10000,MAX_PAGES=MAX_MEMBERS+1,TTL_MS=24*60*60*1000,
  MANUAL_TTL_MS=30*60*1000;
const GUARDS=['courseRevision','catalogEpoch','completionEpoch','enrollmentEpoch',
  'admissionEpoch','activeCount','cohortRevision','termId','termRevision',
  'quizEvidenceEpoch','prerequisiteGlobalEpoch','prerequisiteCohortEpoch'];
const integer=(x,min=0,max=MAX_MEMBERS)=>Number.isSafeInteger(x)&&x>=min&&x<=max;
function key(inst,course,policy,cohort,actor){
  return 'pc_'+createHash('sha256').update(JSON.stringify([inst,course,policy,cohort,actor]))
    .digest('hex').slice(0,48);
}
function validate(row,id,inst,course,policy,cohort,actor){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.courseId!==course||
    row.policyId!==policy||row.cohortId!==cohort||row.actorUid!==actor||
    !['scanning','completed'].includes(row.status)||!integer(row.revision,1,1000000)||
    !integer(row.policyRevision,1,1000000)||!/^[a-f0-9]{64}$/.test(row.policyDigest||'')||
    !integer(row.activeCount)||!integer(row.processed)||!integer(row.eligible)||
    !integer(row.excludedUnadmitted)||row.processed!==row.eligible+row.excludedUnadmitted||
    !integer(row.satisfied,0,row.eligible)||!integer(row.blocked,0,row.eligible)||
    !integer(row.waived,0,row.eligible)||!integer(row.advisory,0,row.eligible)||
    row.satisfied+row.blocked+row.waived+row.advisory!==row.eligible||
    row.processed>row.activeCount||!integer(row.pages,0,MAX_PAGES)||
    !integer(row.expiresAt,1,Number.MAX_SAFE_INTEGER)||
    (row.cursor!==null&&!/^[a-f0-9]{64}$/.test(row.cursor||''))||
    (row.status==='completed'&&(row.processed!==row.activeCount||!row.completedAtUtc))||
    (row.status==='scanning'&&row.completedAtUtc!==null)||
    GUARDS.some(k=>row[k]===undefined&& !k.startsWith('prerequisite'))||
    (row.backgroundEnabled!==undefined&&typeof row.backgroundEnabled!=='boolean')||
    (row.backgroundError!==undefined&&row.backgroundError!==null&&
      !/^[a-z_]{3,80}$/.test(row.backgroundError)))
    throw Error('prerequisite_cohort_scan_integrity_failed');
  return row;
}
function matches(row,guards,policy,digest,at){
  return !!row&&row.expiresAt>at&&row.policyRevision===policy.revision&&
    row.policyDigest===digest&&GUARDS.every(k=>row[k]===guards[k]);
}
function add(state,result){
  if(!result||typeof result.allowed!=='boolean'||typeof result.reason!=='string')
    throw Error('invalid_verified_prerequisite_result');
  const next={satisfied:state.satisfied,blocked:state.blocked,waived:state.waived,
    advisory:state.advisory};
  if(result.reason==='approved_exemption'||result.reason==='outside_policy_window')next.waived++;
  else if(result.satisfied===true)next.satisfied++;
  else if(result.reason==='advisory_only')next.advisory++;
  else if(result.reason==='prerequisites_missing')next.blocked++;
  else throw Error('invalid_verified_prerequisite_result');
  return next;
}
const rate=(part,total)=>Math.round(part*10000/total)/100;
function publicState(row,current){
  if(!row)return null;
  const complete=row.status==='completed'&&current;
  const privacySuppressed=complete&&row.eligible<5;
  const release=complete&&!privacySuppressed;
  return {status:row.status,revision:row.revision,complete,stale:!current,
    processed:row.activeCount<5?null:row.processed,
    expectedActiveCount:row.activeCount<5?null:row.activeCount,
    eligible:release?row.eligible:null,excludedUnadmitted:release?row.excludedUnadmitted:null,
    satisfied:release?row.satisfied:null,blocked:release?row.blocked:null,
    waived:release?row.waived:null,advisory:release?row.advisory:null,
    satisfiedRate:release?rate(row.satisfied,row.eligible):null,
    blockedRate:release?rate(row.blocked,row.eligible):null,
    privacySuppressed,completedAtUtc:complete?row.completedAtUtc:null,
    backgroundEnabled:row.backgroundEnabled===true,
    backgroundError:row.backgroundError||null,
    warning:'Snapshot is not live access eligibility; refresh after assessment or membership changes',
    scope:'completed_verified_admitted_active_cohort_members_no_individual_student_records'};
}
function csv(row,current){
  const r=publicState(row,current);
  if(!r?.complete||r.privacySuppressed)throw Error('prerequisite_cohort_report_not_publishable');
  const esc=require('./safe_csv.cjs').cell;
  return '\ufeff'+[['المؤشر','القيمة'],['الطلاب المعتمدون',r.eligible],
    ['استوفوا الشروط',r.satisfied],['مقفل',r.blocked],
    ['استثناء أو خارج نافذة السريان',r.waived],['إرشادي',r.advisory],
    ['نسبة الاستيفاء',r.satisfiedRate],['نسبة المنع',r.blockedRate],
    ['تاريخ التقرير',r.completedAtUtc]].map(a=>a.map(esc).join(',')).join('\r\n');
}
module.exports={key,validate,matches,add,publicState,csv,GUARDS,MAX_MEMBERS,MAX_PAGES,TTL_MS,MANUAL_TTL_MS};
