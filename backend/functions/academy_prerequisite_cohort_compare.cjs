'use strict';
/** Privacy-preserving cross-cohort comparison; never publishes partial scan counts. */
const S=require('./academy_prerequisite_cohort_logic.cjs');
const Logic=require('./academy_prerequisite_logic.cjs');
const Access=require('./academy_prerequisite_access.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Unit=require('./academy_unit_cohort_rate_transaction.cjs');
const Quiz=require('./academy_competency_cohort_transaction.cjs');
const Xlsx=require('./academy_prerequisite_cohort_xlsx.cjs');
const MAX_COHORTS=8;
function validateIds(ids){
  if(!Array.isArray(ids)||ids.length<2||ids.length>MAX_COHORTS)
    throw Error('prerequisite_comparison_cohort_count_invalid');
  const unique=ids.map(id=>L.identifier(id));
  if(new Set(unique).size!==unique.length)throw Error('prerequisite_comparison_duplicate_cohort');
  return unique;
}
function safe(state,cohortId){
  if(!state?.complete||state.stale||state.privacySuppressed)
    return {cohortId,status:state?.stale?'stale':state?.status||'not_started',
      publishable:false,privacySuppressed:state?.privacySuppressed===true};
  return {cohortId,status:'completed',publishable:true,eligible:state.eligible,
    satisfied:state.satisfied,blocked:state.blocked,waived:state.waived,
    advisory:state.advisory,satisfiedRate:state.satisfiedRate,
    blockedRate:state.blockedRate,completedAtUtc:state.completedAtUtc};
}
async function run({db,input,auth,now=()=>new Date()}){
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId),
    policyId=Logic.policyId(input.policyId),ids=validateIds(input.cohortIds);
  L.member(auth,inst,['admin']);
  const root=db.collection('institutions').doc(inst),at=now().getTime();
  if(!Number.isSafeInteger(at)||at<=0)throw Error('invalid_server_clock');
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    await Cohort.permission(tx,root,anc,auth,'approve');
    const p=await Access.policyRecord(tx,root,policyId,courseId);
    if(!p||p.status!=='published'||p.cohortId)
      throw Error('prerequisite_comparison_requires_general_published_policy');
    const digest=Logic.digest(p),rows=[];
    for(const cohortId of ids){
      const policy=await Access.activePolicy(tx,root,courseId,p.targetType,p.targetId,cohortId);
      if(policy?.policyId!==policyId){rows.push({cohortId,status:'overridden',publishable:false});continue;}
      const id=S.key(inst,courseId,policyId,cohortId,auth.uid),
        ref=root.collection('academy_prerequisite_cohort_scans').doc(id),snap=await tx.get(ref);
      if(!snap.exists){rows.push(safe(null,cohortId));continue;}
      const record=S.validate(snap.data(),id,inst,courseId,policyId,cohortId,auth.uid),
        audit=await tx.get(root.collection('academy_prerequisite_cohort_audit').doc(
          `${id}_r${record.revision}`));
      if(!audit.exists||audit.data()?.revision!==record.revision||
        audit.data()?.recordId!==id||audit.data()?.digest!==L.digest(record))
        throw Error('prerequisite_comparison_audit_failed');
      const guards={...await Unit.readGuards(tx,root,anc,cohortId),
        quizEvidenceEpoch:await Quiz.epochRead(tx,root,courseId,cohortId),...await require('./academy_prerequisite_evidence_epoch.cjs').read(tx,root,cohortId)};
      rows.push(safe(S.publicState(record,S.matches(record,guards,p,digest,at)),cohortId));
    }
    const complete=rows.every(r=>r.publishable===true);
    if(input.action==='cohortCompareExport'){
      if(!complete)throw Error('prerequisite_comparison_not_publishable');
      const wb=Xlsx.workbook([[['الشعبة','المؤهلون','المستوفون','المقفلون','الإعفاءات','الإرشادي','الاستيفاء %','القفل %'],
        ...rows.map(r=>[r.cohortId,r.eligible,r.satisfied,r.blocked,r.waived,r.advisory,
          r.satisfiedRate,r.blockedRate])],
        [['الحقل','القيمة'],['الدورة',courseId],['السياسة',policyId],
          ['النطاق','مقارنة نتائج ممحصة ومكتملة للعضويات المعتمدة فقط'],
          ['الخصوصية','لا تُصدّر أي بيانات طلاب فردية أو مجموعات دون 5']]]);
      return {xlsxBase64:wb.toString('base64'),filename:'prerequisite_cohort_comparison.xlsx',
        scope:'complete_aggregate_only'};
    }
    return {items:rows,complete,privacyPreserved:true,
      warning:'Reports are historical snapshots, never direct access decisions'};
  });
}
module.exports={run,validateIds,safe,MAX_COHORTS};
