'use strict';
/** Resumable, audit-backed, entire-cohort prerequisite report. One learner per transaction. */
const S=require('./academy_prerequisite_cohort_logic.cjs');
const Logic=require('./academy_prerequisite_logic.cjs');
const Access=require('./academy_prerequisite_access.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Unit=require('./academy_unit_cohort_rate_transaction.cjs');
const Proof=require('./academy_lesson_completion_transaction.cjs');
const QuizEpoch=require('./academy_competency_cohort_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const HEX=/^[a-f0-9]{64}$/;
const ACTIONS=new Set(['cohortStart','cohortAdvance','cohortStatus','cohortExport',
  'cohortBackgroundSet','cohortExportXlsx','cohortCompare','cohortCompareExport']);
async function run({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    Object.keys(input).some(x=>!['action','institutionId','courseId','policyId',
      'cohortId','expectedRevision','backgroundEnabled','cohortIds'].includes(x))||
    !ACTIONS.has(input.action))
    throw Error('invalid_prerequisite_cohort_request');
  if(['cohortCompare','cohortCompareExport'].includes(input.action))
    return require('./academy_prerequisite_cohort_compare.cjs').run({db,input,auth,now});
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId),
    policyId=Logic.policyId(input.policyId),cohortId=L.identifier(input.cohortId);
  L.member(auth,inst,['admin']);
  const root=db.collection('institutions').doc(inst);
  const id=S.key(inst,courseId,policyId,cohortId,auth.uid);
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    await Cohort.permission(tx,root,anc,auth,'approve');
    const policy=await Access.policyRecord(tx,root,policyId,courseId);
    if(!policy||policy.status!=='published'||policy.cohortId&&policy.cohortId!==cohortId)
      throw Error('prerequisite_cohort_policy_not_active');
    const active=await Access.activePolicy(tx,root,courseId,policy.targetType,
      policy.targetId,cohortId);
    if(active?.policyId!==policyId)throw Error('prerequisite_cohort_policy_overridden');
    const guards={...await Unit.readGuards(tx,root,anc,cohortId),
      quizEvidenceEpoch:await QuizEpoch.epochRead(tx,root,courseId,cohortId),...await require('./academy_prerequisite_evidence_epoch.cjs').read(tx,root,cohortId)},
      digest=Logic.digest(policy),
      at=now().getTime();
    if(!Number.isSafeInteger(at)||at<=0)throw Error('invalid_server_clock');
    const ref=root.collection('academy_prerequisite_cohort_scans').doc(id),
      audits=root.collection('academy_prerequisite_cohort_audit');
    const snapshot=await tx.get(ref),old=snapshot.exists?
      S.validate(snapshot.data(),id,inst,courseId,policyId,cohortId,auth.uid):null;
    if(old){const audit=await tx.get(audits.doc(`${id}_r${old.revision}`));
      if(!audit.exists||audit.data()?.recordId!==id||
        audit.data()?.digest!==L.digest(old)||audit.data()?.revision!==old.revision)
        throw Error('prerequisite_cohort_audit_failed');}
    const current=S.matches(old,guards,policy,digest,at);
    if(input.action==='cohortStatus')return {report:S.publicState(old,current),current};
    if(input.action==='cohortExport')return {csv:S.csv(old,current),
      scope:'completed_full_roster_aggregate_only'};
    if(input.action==='cohortExportXlsx'){
      const state=S.publicState(old,current);
      const buffer=require('./academy_prerequisite_cohort_xlsx.cjs').fromReport(state,
        {courseId,policyId,cohortId});
      return {xlsxBase64:buffer.toString('base64'),
        filename:'prerequisite_cohort_report.xlsx',scope:'completed_aggregate_only'};
    }
    const persist=next=>{
      const data={...next,updatedAt:serverTimestamp()};
      if(old)tx.set(ref,{...data,createdAt:old.createdAt});
      else tx.create(ref,{...data,createdAt:serverTimestamp()});
      tx.create(audits.doc(`${id}_r${next.revision}`),{recordId:id,
        revision:next.revision,digest:L.digest(next),action:input.action,
        actorUid:auth.uid,at:serverTimestamp()});
    };
    if(input.action==='cohortBackgroundSet'){
      if(!old||!current||old.status!=='scanning')
        throw Error('prerequisite_background_scan_not_active');
      if(typeof input.backgroundEnabled!=='boolean')
        throw Error('prerequisite_background_flag_required');
      L.revision(input.expectedRevision,old.revision);
      const next={...old,revision:old.revision+1,
        backgroundEnabled:input.backgroundEnabled,backgroundError:null,
        backgroundUpdatedAtUtc:new Date(at).toISOString(),
        expiresAt:input.backgroundEnabled?at+S.TTL_MS:Math.min(old.expiresAt,at+S.MANUAL_TTL_MS)};
      persist(next);return {report:S.publicState(next,true),current:true};
    }
    if(input.action==='cohortStart'){
      L.revision(input.expectedRevision,old?.revision||0);
      if(current&&old?.status==='scanning')throw Error('prerequisite_cohort_scan_running');
      const next={recordId:id,institutionId:inst,courseId,policyId,cohortId,
        actorUid:auth.uid,status:'scanning',revision:(old?.revision||0)+1,
        policyRevision:policy.revision,policyDigest:digest,...guards,
        cursor:null,processed:0,eligible:0,excludedUnadmitted:0,
        satisfied:0,blocked:0,waived:0,advisory:0,pages:0,
        completedAtUtc:null,expiresAt:at+(input.backgroundEnabled===true?S.TTL_MS:S.MANUAL_TTL_MS),
        backgroundEnabled:input.backgroundEnabled===true,backgroundError:null,
        backgroundUpdatedAtUtc:new Date(at).toISOString()};
      S.validate(next,id,inst,courseId,policyId,cohortId,auth.uid);
      persist(next);return {report:S.publicState(next,true),current:true};
    }
    if(!old||!current)throw Error('prerequisite_cohort_scan_stale_restart_required');
    if(old.status!=='scanning')throw Error('prerequisite_cohort_scan_completed');
    L.revision(input.expectedRevision,old.revision);
    if(old.pages>=S.MAX_PAGES)throw Error('prerequisite_cohort_scan_page_limit');
    let q=root.collection('academy_department_memberships')
      .where('cohortId','==',cohortId).where('active','==',true).orderBy('__name__');
    if(old.cursor)q=q.startAfter(old.cursor);
    const page=await tx.get(q.limit(2)),member=page.docs[0],counts={
      satisfied:old.satisfied,blocked:old.blocked,waived:old.waived,advisory:old.advisory};
    let eligible=old.eligible,excludedUnadmitted=old.excludedUnadmitted;
    if(member){const m=member.data();
      if(!HEX.test(member.id)||!m||m.cohortId!==cohortId||m.active!==true||
        m.departmentId!==anc.department.recordId||
        member.id!==D.enrollmentKey(anc.department.recordId,cohortId,m.studentUid))
        throw Error('prerequisite_cohort_membership_integrity_failed');
      let proof;
      try{proof=await Proof.employeeProof(tx,root,auth,anc,cohortId,m.studentUid,'approve');}
      catch(e){if(e.message==='program_admission_required')excludedUnadmitted++;else throw e;}
      if(proof){
        if(proof.enrollmentRecordId!==m.recordId)
          throw Error('prerequisite_cohort_enrollment_mismatch');
        eligible++;
        const day=now().toISOString().slice(0,10),waived=
          await Access.exemption(tx,root,policy,m.studentUid,cohortId,day);
        let result;
        if(waived||policy.startOn&&day<policy.startOn||policy.endOn&&day>policy.endOn)
          result=Logic.evaluate(policy,[],day,waived);
        else{
          const verified=[];
          for(const c of policy.conditions)verified.push(await Access.sourcePassed(
            tx,root,anc.course,c,m.studentUid,cohortId,proof));
          result=Logic.evaluate(policy,verified,day,false);
        }
        Object.assign(counts,S.add(counts,result));
      }
    }
    const processed=old.processed+(member?1:0),done=page.size<=1;
    if(processed>S.MAX_MEMBERS||processed>old.activeCount||
      done&&processed!==old.activeCount)
      throw Error('prerequisite_cohort_roster_changed');
    const next={...old,revision:old.revision+1,processed,eligible,
      excludedUnadmitted,...counts,pages:old.pages+1,cursor:member?member.id:old.cursor,
      status:done?'completed':'scanning',backgroundEnabled:done?false:old.backgroundEnabled===true,
      completedAtUtc:done?new Date(at).toISOString():null};
    S.validate(next,id,inst,courseId,policyId,cohortId,auth.uid);
    persist(next);return {report:S.publicState(next,true),current:true};
  });
}
module.exports={run};
