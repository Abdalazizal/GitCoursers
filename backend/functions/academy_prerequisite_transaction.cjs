'use strict';
/** V6.53: trusted prerequisites governance; no direct Firestore client access. */
const Logic=require('./academy_prerequisite_logic.cjs');
const Access=require('./academy_prerequisite_access.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const Skill=require('./academy_competencies_transaction.cjs');
const Exam=require('./academy_exam_eligibility.cjs');
const {verifyCourseEnrollment}=require('./academy_internal_course_link.cjs');
const {verifyLatestAudit}=require('./academy_program_admissions_transaction.cjs');
const LIMIT=100;
function refs(root){return {root,policies:root.collection('academy_prerequisite_policies'),
  audit:root.collection('academy_prerequisite_audit'),
  exemptions:root.collection('academy_prerequisite_exemptions'),
  exemptionAudit:root.collection('academy_prerequisite_exemption_audit')};}
function event(tx,ref,row,action,auth,stamp){
  tx.create(ref.doc(`${row.policyId||row.recordId}_r${row.revision}`),{
    policyId:row.policyId||null,recordId:row.recordId||null,
    revision:row.revision,digest:Logic.digest(row),action,actorUid:auth.uid,
    snapshot:row.policyId?Logic.publicRow(row):null,
    at:stamp(),schemaVersion:1});
}
function save(tx,ref,old,next){if(old)tx.set(ref,next);else tx.create(ref,next);}
async function source(tx,root,anc,profile){
  const {course}=anc,inst=root.id;
  if(profile.targetType==='course'&&profile.targetId!==course.recordId)
    throw Error('prerequisite_target_outside_course');
  if(profile.targetType==='unit'&&!(course.outline||[]).some(u=>u.id===profile.targetId))
    throw Error('prerequisite_target_outside_course');
  if(profile.targetType==='lesson'){
    const d=await tx.get(root.collection('academy_catalog').doc(profile.targetId));
    if(!d.exists||d.data()?.recordId!==profile.targetId||d.data()?.type!=='lesson'||
      d.data()?.parentId!==course.recordId||d.data()?.status!=='published'||
      d.data()?.institutionId!==inst)throw Error('prerequisite_target_outside_course');
  }
  for(const c of profile.conditions){
    if(profile.targetType==='course'&&
      !['official_exam','course','certificate','equivalency'].includes(c.type))
      throw Error('course_gate_requires_external_approved_exam');
    if(c.type==='lesson'){
      const d=await tx.get(root.collection('academy_catalog').doc(c.id));
      if(!d.exists||d.data()?.recordId!==c.id||d.data()?.type!=='lesson'||
        d.data()?.parentId!==course.recordId||d.data()?.status!=='published'||
        d.data()?.institutionId!==inst)throw Error('prerequisite_source_unpublished');
      if(profile.targetType==='unit'&&d.data().unitId===profile.targetId)
        throw Error('prerequisite_implicit_unit_cycle');
    }else if(c.type==='unit'){
      if(!(course.outline||[]).some(u=>u.id===c.id))throw Error('prerequisite_source_unpublished');
      if(profile.targetType==='lesson'){
        const target=await tx.get(root.collection('academy_catalog').doc(profile.targetId));
        if(target.exists&&target.data()?.unitId===c.id)
          throw Error('prerequisite_implicit_unit_cycle');
      }
    }else if(c.type==='course'){
      if(c.id===course.recordId)throw Error('prerequisite_self_dependency');
      const prior=await Course.courseAncestry(tx,root,inst,c.id);
      if(prior.department.recordId!==anc.department.recordId)
        throw Error('cross_course_department_scope_not_approved');
    }else if(c.type==='certificate'||c.type==='equivalency'){
      if(c.minScore!==100)throw Error('credential_condition_score_unsupported');
    }else if(c.type==='quiz'){
      const q=await P.quizRow(tx,P.context({collection:()=>root},inst),c.id);
      const d=await tx.get(root.collection('academy_catalog').doc(q.lessonId));
      if(q.status!=='published'||!d.exists||d.data()?.parentId!==course.recordId)
        throw Error('prerequisite_source_unpublished');
    }else if(c.type==='assignment'){
      const a=await T.assignmentRow(tx,T.context({collection:()=>root},inst),c.id);
      const d=await tx.get(root.collection('academy_catalog').doc(a.lessonId));
      if(a.status!=='published'||!d.exists||d.data()?.parentId!==course.recordId)
        throw Error('prerequisite_source_unpublished');
    }else if(c.type==='competency'){
      const s=await Skill.record(tx,Skill.context({collection:()=>root},inst),c.id,
        inst,course.recordId);
      if(!s||s.status!=='published')throw Error('prerequisite_source_unpublished');
    }else if(c.type==='official_exam'){
      if(!profile.cohortId)throw Error('official_exam_requires_cohort_scope');
      const e=await Exam.readExam({tx,root,examId:c.id,institutionId:inst});
      if(e.status!=='approved'||e.cohortId!==profile.cohortId||
        e.departmentId!==anc.department.recordId||e.courseId!==anc.track.recordId)
        throw Error('prerequisite_exam_scope_mismatch');
    }
  }
}
async function allPolicies(tx,c,courseId){
  const docs=await tx.get(c.policies.where('courseId','==',courseId).limit(LIMIT+1));
  if(docs.size>LIMIT)throw Error('prerequisite_course_policy_limit');
  const rows=[];
  for(const doc of docs.docs)rows.push(await Access.policyRecord(tx,c.root,doc.id,courseId));
  return rows;
}
function assertRev(input,old){L.revision(input.expectedRevision,old?.revision||0);}
function reason(input,min=8){const r=input.reason;
  if(typeof r!=='string'||r.trim().length<min||r.length>400)
    throw Error('prerequisite_reason_required');return r.trim();}
function output(p){return {item:Logic.publicRow(p),status:p.status,revision:p.revision,
  scope:'trusted_reviewed_academic_prerequisites_not_official_grades'};}
async function verifiedStudent(tx,root,anc,auth,cohortId){
  const proof=(await T.learner(tx,{root},auth,anc,cohortId,{readOnlyEligibilityPreview:true})).proof;
  return proof;
}
async function validExemptionStudent(tx,root,anc,uid,cohortId,auth){
  const admission=root.collection('academy_program_admissions').doc(anc.program.recordId);
  const snap=await tx.get(admission.collection('applications').doc(uid));
  const row=snap.exists?snap.data():null;
  if(!row||row.status!=='admitted'||row.studentUid!==uid)
    throw Error('prerequisite_student_not_admitted');
  await verifyLatestAudit(tx,{root,catalog:root.collection('academy_catalog').doc(
    anc.program.recordId),audits:admission.collection('audit')},row);
  await verifyCourseEnrollment({tx,root,auth,institutionId:root.id,
    courseContext:{departmentId:anc.department.recordId,trackId:anc.track.recordId,cohortId},
    disciplineId:anc.discipline.recordId,studentUid:uid,right:'edit'});
}
async function run({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>
      (['xlsxPreview','xlsxCreateDrafts'].includes(input?.action)?125000:14000))
    throw Error('invalid_prerequisite_request');
  const action=input.action,inst=L.identifier(input.institutionId,L.INST),
    courseId=L.identifier(input.courseId),role=L.member(auth,inst);
  const actions=['list','detail','history','simulate','impact','save','submit',
    'approve','reject','retire','evaluate','exemptionList','exemptionRequest',
    'exemptionDecide','exemptionRevoke','versionDetail','restoreDraft',
    'batchPreview','batchCreateDrafts','batchRetire',
    'cohortStart','cohortAdvance','cohortStatus','cohortExport',
    'cohortBackgroundSet','cohortExportXlsx','cohortCompare','cohortCompareExport',
    'recognitionRequest','recognitionReview','recognitionRevoke','recognitionStatus',
    'xlsxTemplate','xlsxPreview','xlsxCreateDrafts',
    'unlockSubscribe','unlockStatus','unlockCancel',
    'graphLayoutGet','graphLayoutSave'];
  if(!actions.includes(action))throw Error('invalid_prerequisite_action');
  if(role==='student'&&!['evaluate','recognitionStatus',
    'unlockSubscribe','unlockStatus','unlockCancel'].includes(action))
    throw Error('permission_denied');
  if(['graphLayoutGet','graphLayoutSave'].includes(action))
    return require('./academy_prerequisite_graph_layout.cjs').run({db,input,auth,serverTimestamp});
  if(['unlockSubscribe','unlockStatus','unlockCancel'].includes(action))
    return require('./academy_prerequisite_unlock_notifications.cjs').run({
      db,input,auth,serverTimestamp,now});
  if(['recognitionRequest','recognitionReview','recognitionRevoke','recognitionStatus'].includes(action))
    return require('./academy_prerequisite_recognitions.cjs').run({db,input,auth,serverTimestamp,now});
  if(action==='xlsxTemplate')return db.runTransaction(async tx=>{
    const root=db.collection('institutions').doc(inst);
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    await Cohort.permission(tx,root,anc,auth,'view');
    const data=require('./academy_prerequisite_xlsx_import.cjs').template();
    return {xlsxBase64:data.toString('base64'),filename:'prerequisite_import_template.xlsx'};
  });
  if(['xlsxPreview','xlsxCreateDrafts'].includes(action))
    return require('./academy_prerequisite_xlsx_import.cjs').run({db,input,auth,serverTimestamp});
  if(['batchPreview','batchCreateDrafts','batchRetire'].includes(action))
    return require('./academy_prerequisite_bulk.cjs').run({db,input,auth,serverTimestamp});
  if(['cohortStart','cohortAdvance','cohortStatus','cohortExport',
      'cohortBackgroundSet','cohortExportXlsx','cohortCompare','cohortCompareExport'].includes(action))
    return require('./academy_prerequisite_cohort_transaction.cjs').run({
      db,input,auth,serverTimestamp,now});
  const root=db.collection('institutions').doc(inst),c=refs(root);
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    if(action==='evaluate'){
      const cohortId=L.identifier(input.cohortId),targetType=input.targetType;
      if(!Logic.TARGETS.has(targetType))throw Error('invalid_prerequisite_target');
      const targetId=L.identifier(input.targetId);
      if(targetType==='course'&&targetId!==courseId||
        targetType==='unit'&&!(anc.course.outline||[]).some(u=>u.id===targetId))
        throw Error('prerequisite_target_outside_course');
      if(targetType==='lesson'){
        const lesson=await tx.get(root.collection('academy_catalog').doc(targetId));
        if(!lesson.exists||lesson.data()?.parentId!==courseId||
          lesson.data()?.type!=='lesson'||lesson.data()?.status!=='published')
          throw Error('prerequisite_target_outside_course');
      }
      const proof=await verifiedStudent(tx,root,anc,auth,cohortId);
      return {result:await Access.evaluateTarget(tx,root,anc.course,targetType,
        targetId,auth.uid,cohortId,proof,now()),scope:'verified_enrolled_student_only'};
    }
    const right=['approve','reject','retire','exemptionDecide','exemptionRevoke'].includes(action)?
      'approve':['save','submit','exemptionRequest','restoreDraft'].includes(action)?'edit':'view';
    await Cohort.permission(tx,root,anc,auth,right);
    if(action==='list'){
      const cursor=input.cursor?L.identifier(input.cursor):null;
      let q=c.policies.where('courseId','==',courseId).orderBy('__name__');
      if(cursor)q=q.startAfter(cursor);
      const docs=await tx.get(q.limit(21)),rows=[];
      for(const doc of docs.docs.slice(0,20)){
        const p=await Access.policyRecord(tx,root,doc.id,courseId);
        if(role==='teacher'&&p.ownerUid!==auth.uid)continue;
        rows.push(Logic.publicRow(p));
      }
      return {items:rows,hasMore:docs.size>20,
        nextCursor:docs.size>20?docs.docs[19].id:null,
        scope:'authorized_course_policy_page_not_global_totals'};
    }
    if(action==='simulate'){
      const p=Logic.profile(input.profile);
      const test=input.results;
      if(!Array.isArray(test)||test.length!==p.conditions.length||
        !test.every(v=>typeof v==='boolean'))throw Error('invalid_simulation_facts');
      return {result:Logic.evaluate({...p,status:'published',policyId:'simulation',revision:1},
        test,now().toISOString().slice(0,10)),simulationOnly:true,mayGrantAccess:false};
    }
    if(action==='impact'){
      const type=input.targetType,id=L.identifier(input.targetId);
      if(!Logic.TARGETS.has(type))throw Error('invalid_prerequisite_target');
      const policies=await allPolicies(tx,c,courseId),seen=new Set([`${type}:${id}`]),
        result=[],queue=[`${type}:${id}`];
      while(queue.length){const current=queue.shift();
        for(const p of policies){if(p.status!=='published'||
          !p.conditions.some(x=>`${x.type}:${x.id}`===current))continue;
          const key=`${p.targetType}:${p.targetId}`;
          if(seen.has(key))continue;seen.add(key);queue.push(key);
          result.push({targetType:p.targetType,targetId:p.targetId,
            policyId:p.policyId,cohortId:p.cohortId});}}
      return {affected:result,policyCount:policies.length,
        advisoryOnly:true,countsNotStudentEnrollment:true};
    }
    const id=Logic.policyId(input.policyId),ref=c.policies.doc(id);
    const old=await Access.policyRecord(tx,root,id,courseId);
    if(action==='detail'){
      if(!old||role==='teacher'&&old.ownerUid!==auth.uid)throw Error('prerequisite_not_found');
      return output(old);
    }
    if(action==='history'){
      if(!old||role==='teacher'&&old.ownerUid!==auth.uid)throw Error('prerequisite_not_found');
      const before=input.beforeRevision??old.revision+1;
      if(!Number.isSafeInteger(before)||before<1||before>old.revision+1)
        throw Error('invalid_prerequisite_cursor');
      const items=[];
      for(let r=Math.min(old.revision,before-1);r>=1&&items.length<20;r--){
        const doc=await tx.get(c.audit.doc(`${id}_r${r}`));
        if(!doc.exists||doc.data()?.policyId!==id||doc.data()?.revision!==r)
          throw Error('prerequisite_history_integrity_failed');
        items.push({revision:r,actorUid:doc.data().actorUid,action:doc.data().action,
          digest:doc.data().digest,hasSnapshot:doc.data().snapshot!=null,at:doc.data().at});
      }
      return {items,nextBeforeRevision:items.length===20&&items.at(-1).revision>1?
        items.at(-1).revision:null};
    }
    if(action==='versionDetail'||action==='restoreDraft'){
      if(!old||role==='teacher'&&old.ownerUid!==auth.uid)
        throw Error('prerequisite_not_found');
      const revision=input.sourceRevision;
      if(!Number.isSafeInteger(revision)||revision<1||revision>old.revision)
        throw Error('invalid_prerequisite_cursor');
      const receipt=await tx.get(c.audit.doc(`${id}_r${revision}`));
      if(!receipt.exists||receipt.data()?.policyId!==id||
        receipt.data()?.revision!==revision||!receipt.data()?.snapshot)
        throw Error('prerequisite_historical_snapshot_unavailable');
      const historical=receipt.data().snapshot;
      const previous=L.identifier(historical.targetId);
      if(previous!==old.targetId||historical.courseId!==courseId||
        historical.policyId!==id)throw Error('prerequisite_history_integrity_failed');
      if(action==='versionDetail')return {item:historical,sourceRevision:revision,
        historyOnly:true,notLiveAccess:true};
      const newId=Logic.policyId(input.newPolicyId);
      if(newId===id)throw Error('restore_requires_new_policy_id');
      const oldNew=await tx.get(c.policies.doc(newId));
      if(oldNew.exists)throw Error('restore_target_exists');
      const p=Logic.profile({title:historical.title,description:historical.description,
        targetType:historical.targetType,targetId:historical.targetId,
        cohortId:historical.cohortId,strategy:historical.strategy,
        requiredCount:historical.requiredCount,effect:historical.effect,
        startOn:historical.startOn,endOn:historical.endOn,
        conditions:historical.conditions,replacesPolicyId:old.status==='published'?id:''});
      await source(tx,root,anc,p);
      const restored={...p,policyId:newId,institutionId:inst,courseId,
        status:'draft',revision:1,ownerUid:auth.uid,reviewerUid:null,
        restoredFrom:{policyId:id,revision},createdAt:serverTimestamp(),
        updatedAt:serverTimestamp()};
      tx.create(c.policies.doc(newId),restored);
      event(tx,c.audit,restored,'restoreDraft',auth,serverTimestamp);
      return output(restored);
    }
    if(action==='save'){
      const p=Logic.profile(input.profile);
      assertRev(input,old);
      if(old&&(old.ownerUid!==auth.uid||!['draft','rejected'].includes(old.status)))
        throw Error('prerequisite_edit_locked');
      await source(tx,root,anc,p);
      if(p.replacesPolicyId===id)throw Error('prerequisite_self_replacement');
      const next={...p,policyId:id,institutionId:inst,courseId,
        status:'draft',revision:(old?.revision||0)+1,
        ownerUid:old?.ownerUid||auth.uid,reviewerUid:null,
        createdAt:old?.createdAt||serverTimestamp(),updatedAt:serverTimestamp()};
      save(tx,ref,old,next);event(tx,c.audit,next,'save',auth,serverTimestamp);
      return output(next);
    }
    if(!old)throw Error('prerequisite_not_found');
    if(action==='exemptionList'||action==='exemptionRequest'||
      action==='exemptionDecide'||action==='exemptionRevoke'){
      if(old.status!=='published')throw Error('prerequisite_not_published');
      if(action==='exemptionList'){
        const docs=await tx.get(c.exemptions.where('policyId','==',id).limit(51));
        if(docs.size>50)throw Error('prerequisite_exemption_list_limit');
        const items=[];
        for(const d of docs.docs){const row=d.data();
          const receipt=await tx.get(c.exemptionAudit.doc(`${d.id}_r${row.revision}`));
          if(row.recordId!==d.id||row.institutionId!==inst||
            !receipt.exists||receipt.data()?.digest!==Logic.digest(row))
            throw Error('prerequisite_exemption_audit_failed');
          items.push({recordId:d.id,studentUid:row.studentUid,cohortId:row.cohortId,
            expiresOn:row.expiresOn,status:row.status,revision:row.revision,
            reason:row.reason,requesterUid:row.requesterUid});
        }
        return {items,scope:'one_policy_max_50_exemptions'};
      }
      const studentUid=L.identifier(input.studentUid,L.UID),cohortId=L.identifier(input.cohortId),
        exId=Access.exemptionId(id,studentUid,cohortId),exRef=c.exemptions.doc(exId),
        snap=await tx.get(exRef),prior=snap.exists?snap.data():null;
      if(prior){const receipt=await tx.get(c.exemptionAudit.doc(`${exId}_r${prior.revision}`));
        if(!receipt.exists||receipt.data()?.digest!==Logic.digest(prior))
          throw Error('prerequisite_exemption_audit_failed');}
      assertRev(input,prior);
      if(action==='exemptionRequest'){
        const rationale=reason(input,12),expiresOn=L.date(input.expiresOn??'');
        if(old.cohortId&&old.cohortId!==cohortId||prior?.status==='approved'||
          prior?.status==='submitted')throw Error('prerequisite_exemption_conflict');
        if(expiresOn&&expiresOn<now().toISOString().slice(0,10))
          throw Error('prerequisite_exemption_expired');
        await validExemptionStudent(tx,root,anc,studentUid,cohortId,auth);
        const next={recordId:exId,policyId:id,institutionId:inst,courseId,
          studentUid,cohortId,expiresOn,reason:rationale,status:'submitted',
          revision:(prior?.revision||0)+1,requesterUid:auth.uid,
          reviewerUid:null,createdAt:prior?.createdAt||serverTimestamp(),updatedAt:serverTimestamp()};
        await require('./academy_prerequisite_evidence_epoch.cjs').bump(
          tx,root,cohortId,serverTimestamp);
        save(tx,exRef,prior,next);event(tx,c.exemptionAudit,next,'request',auth,serverTimestamp);
        return {status:next.status,revision:next.revision,recordId:exId};
      }
      if(!prior||auth.uid===prior.requesterUid||role!=='admin')
        throw Error('separation_of_duties');
      if(action==='exemptionDecide'&&prior.status!=='submitted'||
        action==='exemptionRevoke'&&prior.status!=='approved')
        throw Error('prerequisite_exemption_transition_invalid');
      const decision=action==='exemptionRevoke'?'revoked':input.decision;
      if(!['approved','rejected','revoked'].includes(decision))
        throw Error('prerequisite_exemption_transition_invalid');
      if(decision!=='approved')reason(input);
      const next={...prior,status:decision,revision:prior.revision+1,
        reviewerUid:auth.uid,updatedAt:serverTimestamp()};
      await require('./academy_prerequisite_evidence_epoch.cjs').bump(
        tx,root,cohortId,serverTimestamp);
      tx.set(exRef,next);event(tx,c.exemptionAudit,next,decision,auth,serverTimestamp);
      return {status:next.status,revision:next.revision,recordId:exId};
    }
    assertRev(input,old);
    const transitions={submit:['draft','rejected'],approve:['submitted'],
      reject:['submitted'],retire:['published']};
    if(!transitions[action]?.includes(old.status))throw Error('prerequisite_transition_invalid');
    if(action==='submit'){
      if(old.ownerUid!==auth.uid)throw Error('permission_denied');
    }else if(auth.uid===old.ownerUid)throw Error('separation_of_duties');
    const rationale=action==='reject'||action==='retire'?reason(input):'';
    if(action==='approve'){
      await source(tx,root,anc,old);
      const all=await allPolicies(tx,c,courseId);
      const conflicts=all.filter(p=>p.status==='published'&&
        p.targetType===old.targetType&&p.targetId===old.targetId&&p.cohortId===old.cohortId);
      if(conflicts.length>1||conflicts.length===1&&conflicts[0].policyId!==old.replacesPolicyId)
        throw Error('prerequisite_target_already_governed');
      const superseded=conflicts[0];
      const sample=all.filter(p=>p.status==='published'&&p.policyId!==superseded?.policyId);
      sample.push({...old,status:'published'});
      if(Logic.cycles(sample))throw Error('prerequisite_dependency_cycle');
      if(old.targetType==='course'||old.conditions.some(x=>x.type==='course')){
        // Cross-course cycles cannot be detected by a course-local query.
        // Conservatively validate the institution graph, refusing oversized graphs.
        const global=await tx.get(c.policies.where('status','==','published').limit(101));
        if(global.size>100)throw Error('prerequisite_global_graph_requires_batch_validation');
        const rows=[];
        for(const d of global.docs)if(d.id!==superseded?.policyId)
          rows.push(await Access.policyRecord(tx,root,d.id,d.data().courseId));
        rows.push({...old,status:'published'});
        if(Logic.cycles(rows))throw Error('prerequisite_cross_course_dependency_cycle');
      }
      if(superseded){const retired={...superseded,status:'retired',
        revision:superseded.revision+1,reviewerUid:auth.uid,
        updatedAt:serverTimestamp()};
        tx.set(c.policies.doc(retired.policyId),retired);
        event(tx,c.audit,retired,'superseded',auth,serverTimestamp);}
    }
    const status={submit:'submitted',approve:'published',reject:'rejected',retire:'retired'}[action];
    const next={...old,status,revision:old.revision+1,
      reviewerUid:action==='submit'?old.reviewerUid:auth.uid,
      ...(rationale?{decisionReason:rationale}:{}),updatedAt:serverTimestamp()};
    tx.set(ref,next);event(tx,c.audit,next,action,auth,serverTimestamp);
    return output(next);
  });
}
module.exports={run,source,refs};
