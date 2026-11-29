'use strict';
/** Verified, unique-enrollment cohort-wide formative mastery scanning.
 * An aggregate is never published before the entire approved roster has been scanned.
 */
const {createHash}=require('node:crypto');
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const SCOPE='all_verified_active_admitted_unique_cohort_members_formative_quiz_mastery_only';
const MAX_MEMBERS=10000,MAX_PAGES=MAX_MEMBERS+1,TTL_MS=24*60*60*1000;
const HEX=/^[a-f0-9]{64}$/;
const integer=(n,min=0,max=100000000)=>Number.isSafeInteger(n)&&n>=min&&n<=max;
function key(courseId,competencyId,cohortId,actorUid){
  for(const x of [courseId,competencyId,cohortId,actorUid])G.id(x);
  return 'cm_'+createHash('sha256').update(JSON.stringify([courseId,competencyId,cohortId,actorUid]))
    .digest('hex').slice(0,48);
}
function epochKey(courseId,cohortId){
  G.id(courseId);G.id(cohortId);
  return 'ce_'+createHash('sha256').update(JSON.stringify([courseId,cohortId]))
    .digest('hex').slice(0,48);
}
function fingerprint(rows){return createHash('sha256').update(JSON.stringify(rows)).digest('hex');}
function validate(row,recordId,inst,courseId,competencyId,cohortId,actorUid){
  if(!row||row.recordId!==recordId||row.institutionId!==inst||
    row.courseId!==courseId||row.competencyId!==competencyId||row.cohortId!==cohortId||
    row.actorUid!==actorUid||!['scanning','completed'].includes(row.status)||
    !integer(row.revision,1)||!integer(row.activeCount,0,MAX_MEMBERS)||
    !integer(row.enrollmentEpoch)||!integer(row.admissionEpoch)||
    !integer(row.quizEvidenceEpoch)||!integer(row.catalogEpoch)||
    !integer(row.completionEpoch)||!integer(row.courseRevision,1)||
    !integer(row.cohortRevision,1)||!integer(row.termRevision,1)||
    !L.ID.test(row.termId||'')||!HEX.test(row.sourceFingerprint||'')||
    (row.cursor!==null&&!HEX.test(row.cursor||''))||
    !integer(row.processed,0,row.activeCount)||!integer(row.eligible,0,row.processed)||
    !integer(row.excludedUnadmitted,0,MAX_MEMBERS)||
    row.eligible+row.excludedUnadmitted!==row.processed||
    !integer(row.evidenceComplete,0,row.eligible)||
    !integer(row.mastered,0,row.evidenceComplete)||
    !integer(row.blockedPrerequisite,0,row.eligible)||
    !integer(row.scoreSum,0,row.evidenceComplete*100)||
    !integer(row.pages,0,MAX_PAGES)||
    (row.backgroundEnabled!==undefined&&typeof row.backgroundEnabled!=='boolean')||
    (row.backgroundError!==undefined&&(typeof row.backgroundError!=='string'||row.backgroundError.length>100))||
    !integer(row.expiresAt,1,Number.MAX_SAFE_INTEGER)||
    (row.status==='completed'&&(row.processed!==row.activeCount||!row.completedAtUtc))||
    (row.status==='scanning'&&row.completedAtUtc!==null))throw Error('competency_cohort_scan_integrity_failed');
  return row;
}
function rate(value,denominator){return denominator>0?Math.round(value*10000/denominator)/100:null;}
function publicState(row,current){
  if(!row)return null;
  const complete=row.status==='completed'&&current;
  // No rates from partially scanned rosters, and suppress small groups.
  const visible=complete&&row.eligible>=5;
  return {courseId:row.courseId,competencyId:row.competencyId,cohortId:row.cohortId,
    status:row.status,revision:row.revision,pages:row.pages,
    backgroundEnabled:row.backgroundEnabled===true,backgroundError:row.backgroundError||'',processed:row.processed,
    expectedActiveCount:row.activeCount,complete,stale:!current,
    eligible:complete?row.eligible:null,excludedUnadmitted:complete?row.excludedUnadmitted:null,
    evidenceComplete:visible?row.evidenceComplete:null,mastered:visible?row.mastered:null,
    needsFurtherEvidence:visible?row.eligible-row.evidenceComplete:null,
    masteryRatePercent:visible?rate(row.mastered,row.eligible):null,
    evidenceCoveragePercent:visible?rate(row.evidenceComplete,row.eligible):null,
    averageVerifiedScore:visible&&row.evidenceComplete>=5?
      Math.round(row.scoreSum/row.evidenceComplete):null,
    privacySuppressed:complete&&row.eligible<5,completedAtUtc:complete?row.completedAtUtc:null,
    scope:SCOPE,officialGrades:false};
}
module.exports={key,epochKey,fingerprint,validate,publicState,integer,MAX_MEMBERS,MAX_PAGES,TTL_MS,SCOPE};
