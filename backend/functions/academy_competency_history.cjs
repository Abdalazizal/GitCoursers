'use strict';
/** Immutable, de-identified comparative snapshots of *completed* scans only. */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const G=require('./academy_competencies_logic.cjs');
const S=require('./academy_competency_cohort_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const ID=/^hs_[a-f0-9]{48}$/;
function key(scanId,revision){
  if(!/^cm_[a-f0-9]{48}$/.test(scanId)||!S.integer(revision,1,10000000))
    throw Error('invalid_competency_history_key');
  return 'hs_'+createHash('sha256').update(`${scanId}:${revision}`).digest('hex').slice(0,48);
}
function collections(root){return {rows:root.collection('academy_competency_history'),
  audit:root.collection('academy_competency_history_audit')};}
function snapshot(scan){
  if(scan.status!=='completed'||scan.processed!==scan.activeCount||
    scan.eligible<5||!scan.completedAtUtc||!S.integer(scan.evidenceComplete,0,scan.eligible)||
    !S.integer(scan.mastered,0,scan.evidenceComplete))
    throw Error('competency_history_requires_completed_eligible_scan');
  return {historyId:key(scan.recordId,scan.revision),institutionId:scan.institutionId,
    courseId:scan.courseId,competencyId:scan.competencyId,cohortId:scan.cohortId,
    termId:scan.termId,termRevision:scan.termRevision,cohortRevision:scan.cohortRevision,
    sourceScanId:scan.recordId,sourceRevision:scan.revision,
    sourceDigest:L.digest(scan),sourceFingerprint:scan.sourceFingerprint,
    quizEvidenceEpoch:scan.quizEvidenceEpoch,completedAtUtc:scan.completedAtUtc,
    processed:scan.processed,eligible:scan.eligible,mastered:scan.mastered,
    evidenceComplete:scan.evidenceComplete,blockedPrerequisite:scan.blockedPrerequisite,
    scoreSum:scan.scoreSum,scope:'historical_formative_cohort_snapshot_not_current_or_official',
    officialGrades:false};
}
function append(tx,root,scan,stamp){
  if(scan.eligible<5)return; // privacy guard: do not persist small-cohort analytics
  const row=snapshot(scan),{rows,audit}=collections(root);
  tx.create(rows.doc(row.historyId),{...row,createdAt:stamp()});
  tx.create(audit.doc(row.historyId),{historyId:row.historyId,digest:L.digest(row),at:stamp()});
}
async function read(tx,refs,id,inst,courseId,competencyId){
  if(!ID.test(id||''))throw Error('invalid_competency_history_id');
  const doc=await tx.get(refs.rows.doc(id));
  if(!doc.exists)throw Error('competency_history_not_found');
  const row=doc.data();
  if(row.historyId!==id||row.institutionId!==inst||row.courseId!==courseId||
    row.competencyId!==competencyId||row.historyId!==key(row.sourceScanId,row.sourceRevision)||
    row.eligible<5||!S.integer(row.mastered,0,row.evidenceComplete)||
    !S.integer(row.evidenceComplete,0,row.eligible)||
    row.officialGrades!==false)throw Error('competency_history_integrity_failed');
  const receipt=await tx.get(refs.audit.doc(id));
  if(!receipt.exists||receipt.data()?.historyId!==id||
    receipt.data()?.digest!==L.digest((({createdAt,...body})=>body)(row)))
    throw Error('competency_history_audit_failed');
  return row;
}
function visible(row){
  const rate=(n,d)=>d?Math.round(n*10000/d)/100:null;
  return {historyId:row.historyId,cohortId:row.cohortId,termId:row.termId,
    termRevision:row.termRevision,completedAtUtc:row.completedAtUtc,
    eligible:row.eligible,evidenceComplete:row.evidenceComplete,mastered:row.mastered,
    blockedPrerequisite:row.blockedPrerequisite,
    masteryRatePercent:rate(row.mastered,row.eligible),
    evidenceCoveragePercent:rate(row.evidenceComplete,row.eligible),
    averageVerifiedScore:row.evidenceComplete>=5?
      Math.round(row.scoreSum/row.evidenceComplete):null,
    historical:true,current:false,officialGrades:false,scope:row.scope};
}
function compare(a,b){
  const left=visible(a),right=visible(b);
  return {left,right,sameCurricularSource:a.sourceFingerprint===b.sourceFingerprint,
    sameTerm:a.termId===b.termId,sameCohort:a.cohortId===b.cohortId,
    deltaMasteryPercent:Math.round((right.masteryRatePercent-
      left.masteryRatePercent)*100)/100,
    deltaEvidenceCoveragePercent:Math.round((right.evidenceCoveragePercent-
      left.evidenceCoveragePercent)*100)/100,
    caution:'different_cohorts_and_periods_may_have_different_membership_and_content',
    scope:'historical_formative_comparison_not_official_or_live'};
}
function csv(rows){
  const esc=require('./safe_csv.cjs').cell;
  return '\ufeff'+[['الشعبة','الفصل','تاريخ اللقطة','طلاب مؤهلون',
    'إتقان ٪','تغطية الأدلة ٪','العدد المتقن','مستوى البيانات'],
    ...rows.map(row=>{const v=visible(row);return [v.cohortId,v.termId,v.completedAtUtc,
      v.eligible,v.masteryRatePercent,v.evidenceCoveragePercent,v.mastered,'تاريخي تدريبي'];})]
    .map(row=>row.map(esc).join(',')).join('\r\n');
}
async function run({db,input,auth}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>1500)throw Error('invalid_competency_history_request');
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId),
    competencyId=G.id(input.competencyId),action=input.action;
  L.member(auth,inst,['admin']);
  if(!['cohortHistoryList','cohortHistoryCompare'].includes(action))
    throw Error('invalid_competency_history_action');
  const root=db.collection('institutions').doc(inst),refs=collections(root);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,root,inst,courseId);
    await require('./academy_competency_cohort_transaction.cjs')
      .permission(tx,root,anc,auth,'approve');
    if(action==='cohortHistoryList'){
      if(input.format!==undefined&&input.format!=='csv')throw Error('invalid_competency_history_format');
      const cursor=input.cursor==null?null:String(input.cursor);
      if(cursor&&!ID.test(cursor))throw Error('invalid_competency_history_cursor');
      let q=refs.rows.where('courseId','==',courseId)
        .where('competencyId','==',competencyId).orderBy('__name__');
      if(cursor)q=q.startAfter(cursor);
      const result=await tx.get(q.limit(21)),rows=[];
      for(const doc of result.docs.slice(0,20))
        rows.push(await read(tx,refs,doc.id,inst,courseId,competencyId));
      return {items:rows.map(visible),hasMore:result.size>20,
        nextCursor:result.size>20?result.docs[19].id:null,
        ...(input.format==='csv'?{csv:csv(rows)}:{}),
        scope:'archived_formative_cohort_snapshots_page_not_live'};
    }
    if(input.leftId===input.rightId)throw Error('competency_history_distinct_snapshots_required');
    const a=await read(tx,refs,input.leftId,inst,courseId,competencyId),
      b=await read(tx,refs,input.rightId,inst,courseId,competencyId);
    return compare(a,b);
  });
}
module.exports={key,snapshot,append,read,visible,compare,csv,run};
