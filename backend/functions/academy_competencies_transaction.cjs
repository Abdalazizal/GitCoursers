'use strict';
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const C=require('./academy_course_progress_transaction.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const Dept=require('./academy_department_enterprise_transaction.cjs');
const Gate=require('./academy_lesson_access_logic.cjs');
const Prereq=require('./academy_unit_prerequisites.cjs');
function context(db,inst){const root=db.collection('institutions').doc(inst);return {root,
  skills:root.collection('academy_competencies'),receipts:root.collection('academy_competency_receipts'),
  versions:root.collection('academy_competency_versions')};}
function actor(input,auth){if(!input||typeof input!=='object'||Array.isArray(input)||JSON.stringify(input).length>15500)throw Error('invalid_competency_request');
  const inst=L.identifier(input.institutionId,L.INST),courseId=G.id(input.courseId);
  return {inst,courseId,role:L.member(auth,inst)};}
async function grant(tx,c,auth,anc,right='view'){
  if(auth.token.role==='student')throw Error('permission_denied');
  if(auth.token.role==='teacher'){
    if(right==='approve'||anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
    return;
  }
  const ref=c.root.collection('academy_department_access').doc(
    Dept.accessKey(anc.department.recordId,auth.uid));
  const snap=await tx.get(ref);
  D.assertAccess(auth,snap.exists?snap.data():null,anc.department.recordId,
    right);
}
async function record(tx,c,id,inst,courseId){
  const snap=await tx.get(c.skills.doc(id));if(!snap.exists)return null;
  const row=G.expect(snap.data(),id,inst,courseId);
  const receipt=await tx.get(c.receipts.doc(`${id}_r${row.revision}`));
  if(!receipt.exists||receipt.data()?.digest!==G.digest(row)||
     receipt.data()?.revision!==row.revision||receipt.data()?.competencyId!==id)
    throw Error('competency_receipt_failed');
  return row;
}
function write(tx,c,row,action,auth,stamp,isNew){
  const ref=c.skills.doc(row.competencyId);
  if(isNew)tx.create(ref,{...row,createdAt:stamp(),updatedAt:stamp()});
  else tx.set(ref,{...row,createdAt:row.createdAt??stamp(),updatedAt:stamp()});
  // Historical snapshots are immutable, stored in the SAME transaction as the
  // live document and receipt. Pre-V6.46 revisions intentionally have no snapshots.
  const {createdAt,updatedAt,...body}=row;
  tx.create(c.versions.doc(`${row.competencyId}_r${row.revision}`),{
    competencyId:row.competencyId,revision:row.revision,courseId:row.courseId,
    institutionId:row.institutionId,digest:G.digest(body),body,at:stamp()});
  tx.create(c.receipts.doc(`${row.competencyId}_r${row.revision}`),{
    competencyId:row.competencyId,revision:row.revision,
    snapshot:true,digest:G.digest(row),actorUid:auth.uid,action,at:stamp()});
}
/** Only revisions made after enabling snapshots can be restored. */
async function readVersion(tx,c,skillId,revision,inst,courseId){
  if(!Number.isSafeInteger(revision)||revision<1)throw Error('invalid_competency_revision');
  const key=`${skillId}_r${revision}`;
  const receipt=await tx.get(c.receipts.doc(key));
  if(!receipt.exists||receipt.data()?.competencyId!==skillId||
     receipt.data()?.revision!==revision)throw Error('competency_receipt_failed');
  if(receipt.data().snapshot!==true)throw Error('competency_snapshot_unavailable');
  const snap=await tx.get(c.versions.doc(key)),v=snap.exists?snap.data():null;
  if(!v||v.revision!==revision||v.competencyId!==skillId||
      v.institutionId!==inst||v.courseId!==courseId||
      v.body?.competencyId!==skillId||v.body?.revision!==revision||
      G.digest(v.body)!==v.digest||v.digest!==receipt.data().digest)
    throw Error('competency_snapshot_integrity_failed');
  return v.body;
}
/** All dependency checks and writes run in one transaction. */
async function links(tx,c,inst,courseId,profile,selfId){
  for(const lessonId of profile.lessonIds){
    const snap=await tx.get(c.root.collection('academy_catalog').doc(lessonId));
    const row=snap.exists?snap.data():null;
    if(!row||row.recordId!==lessonId||row.institutionId!==inst||
      row.type!=='lesson'||row.status!=='published'||row.parentId!==courseId)
      throw Error('competency_lesson_not_published');
  }
  if(profile.lessonIds.length===0||profile.quizIds.length<profile.minimumEvidence)
    throw Error('competency_evidence_not_ready');
  for(const quizId of profile.quizIds){
    const quiz=await P.quizRow(tx,{root:c.root,quizzes:c.root.collection('academy_practice_quizzes'),
      audit:c.root.collection('academy_practice_quiz_audit')},quizId);
    if(quiz.status!=='published'||!profile.lessonIds.includes(quiz.lessonId))
      throw Error('competency_quiz_lesson_mismatch');
  }
  for(const prerequisiteId of profile.prerequisiteIds){
    if(prerequisiteId===selfId)throw Error('competency_cycle');
    const row=await record(tx,c,prerequisiteId,inst,courseId);
    if(!row||row.status!=='published')throw Error('competency_prerequisite_not_published');
    // Published prerequisites are immutable and already checked for cycles.
    if(row.prerequisiteIds.includes(selfId))throw Error('competency_cycle');
  }
}
async function run({db,input,auth,serverTimestamp,now=()=>new Date()}){
  const {inst,courseId,role}=actor(input,auth),action=input.action,c=context(db,inst);
  const allowed=new Set(['list','detail','save','submit','approve','reject','retirePropose','retireDecide','studentMatrix','clone','history','versionDetail','versionCompare','restoreVersion']);
  if(!allowed.has(action))throw Error('invalid_competency_action');
  const cursor=input.cursor==null?null:G.id(input.cursor);
  return db.runTransaction(async tx=>{
    const anc=await C.courseAncestry(tx,c.root,inst,courseId);
    if(action==='studentMatrix'){
      if(role!=='student')throw Error('permission_denied');
      const cohortId=G.id(input.cohortId);
      const enrollment=await T.learner(tx,T.context(db,inst),auth,anc,cohortId);
      let q=c.skills.where('courseId','==',courseId).orderBy('__name__');
      if(cursor)q=q.startAfter(cursor);
      const page=await tx.get(q.limit(6));
      const items=[];
      for(const doc of page.docs.slice(0,5)){
        const skill=await record(tx,c,doc.id,inst,courseId);
        if(skill.status!=='published')continue;
        let visible=true;
        for(const lessonId of skill.lessonIds){
          const ls=await tx.get(c.root.collection('academy_catalog').doc(lessonId));
          const lesson=ls.exists?ls.data():null;
          if(!lesson||lesson.recordId!==lessonId||lesson.parentId!==courseId||
             lesson.status!=='published'||!Gate.isAvailable(lesson,anc.course,now())){
            visible=false;break;
          }
          try{await Prereq.assertLessonUnlocked(tx,c.root,anc.course,lesson,
            auth.uid,cohortId,enrollment.proof);}catch(e){
            if(/^(unit|lesson|previous|prerequisite|course)/.test(String(e.message)))visible=false;
            else throw e;
          }
          if(!visible)break;
        }
        if(!visible)continue;
        const scores=[];
        const quizCtx=P.context(db,inst);
        for(const quizId of skill.quizIds){
          const quiz=await P.quizRow(tx,quizCtx,quizId);
          if(quiz.status!=='published'||!skill.lessonIds.includes(quiz.lessonId))
            throw Error('competency_evidence_stale');
          const result=(await P.attemptRow(tx,quizCtx,quizId,auth.uid)).row;
          if(result&&result.cohortId===cohortId&&
             result.enrollmentRecordId===enrollment.proof.enrollmentRecordId)
            scores.push({quizId,bestPercentage:result.bestPercentage});
        }
        const evidence=G.mastery(skill,scores);
        // A locked prerequisite skill can never be represented as fully achieved.
        const unmet=[];
        for(const prereqId of skill.prerequisiteIds){
          const dep=await record(tx,c,prereqId,inst,courseId);
          if(!dep||dep.status!=='published')throw Error('competency_prerequisite_stale');
          const depScores=[];
          for(const quizId of dep.quizIds){
            const q=await P.quizRow(tx,P.context(db,inst),quizId);
            if(q.status!=='published'||!dep.lessonIds.includes(q.lessonId))
              throw Error('competency_evidence_stale');
            const result=(await P.attemptRow(tx,P.context(db,inst),quizId,auth.uid)).row;
            if(result&&result.cohortId===cohortId&&
                result.enrollmentRecordId===enrollment.proof.enrollmentRecordId)
              depScores.push({quizId,bestPercentage:result.bestPercentage});
          }
          if(!G.mastery(dep,depScores).mastered)unmet.push(prereqId);
        }
        items.push({id:skill.competencyId,title:skill.title,kind:skill.kind,domain:skill.domain,
          levels:skill.levels,unmetPrerequisiteCount:unmet.length,
          ...evidence,mastered:evidence.mastered&&unmet.length===0});
      }
      return {items,hasMore:page.size>5,nextCursor:page.size>5?page.docs[4].id:null,
        scope:'enrolled_student_verifiable_formative_evidence_only'};
    }
    await grant(tx,c,auth,anc,action==='approve'||action==='reject'||action==='retireDecide'
      ?'approve':['list','detail','history','versionDetail','versionCompare'].includes(action)?'view':'edit');
    if(action==='list'){
      if(input.format!==undefined&&input.format!=='csv')
        throw Error('invalid_competency_export_format');
      let q=c.skills.where('courseId','==',courseId).orderBy('__name__');
      if(cursor)q=q.startAfter(cursor);
      const page=await tx.get(q.limit(21)),items=[];
      for(const doc of page.docs.slice(0,20)){
        const row=await record(tx,c,doc.id,inst,courseId);
        if(role==='teacher'&&row.ownerUid!==auth.uid)continue;
        items.push(G.summary(row));
      }
      const metrics={skills:items.filter(x=>x.kind==='skill').length,
        competencies:items.filter(x=>x.kind==='competency').length,
        published:items.filter(x=>x.status==='published').length,
        submitted:items.filter(x=>x.status==='submitted').length,
        drafts:items.filter(x=>x.status==='draft'||x.status==='rejected').length};
      return {items,metrics,hasMore:page.size>20,
        nextCursor:page.size>20?page.docs[19].id:null,
        ...(input.format==='csv'?{csv:G.csv(items)}:{}),
        scope:'staff_competencies_page_not_all_course_totals'};
    }
    const skillId=G.id(input.competencyId);
    const previous=await record(tx,c,skillId,inst,courseId);
    if(action==='detail'){
      if(!previous||role==='teacher'&&previous.ownerUid!==auth.uid)
        throw Error('competency_not_found');
      return {item:G.summary(previous),scope:'authorized_competency_detail'};
    }
    if(action==='history'){
      if(!previous||role==='teacher'&&previous.ownerUid!==auth.uid)
        throw Error('competency_not_found');
      const before=input.beforeRevision==null?previous.revision+1:input.beforeRevision;
      if(!Number.isSafeInteger(before)||before<1||before>previous.revision+1)
        throw Error('invalid_competency_cursor');
      const items=[];
      for(let rev=Math.min(before-1,previous.revision);rev>=1&&items.length<20;rev--){
        const rs=await tx.get(c.receipts.doc(`${skillId}_r${rev}`));
        if(!rs.exists||rs.data()?.revision!==rev||rs.data()?.competencyId!==skillId||
           typeof rs.data()?.digest!=='string')throw Error('competency_receipt_failed');
        items.push({revision:rev,action:rs.data().action,actorUid:rs.data().actorUid,
          hasSnapshot:rs.data().snapshot===true,digest:rs.data().digest,at:rs.data().at});
      }
      return {items,nextBeforeRevision:items.length===20&&items.at(-1).revision>1?
        items.at(-1).revision:null,
        scope:'audited_events_with_snapshots_only_for_new_revisions'};
    }
    if(action==='versionDetail'||action==='versionCompare'||action==='restoreVersion'){
      if(!previous||role==='teacher'&&previous.ownerUid!==auth.uid)
        throw Error('competency_not_found');
      const rev=input.sourceRevision;
      if(!Number.isSafeInteger(rev)||rev<1||rev>previous.revision)
        throw Error('invalid_competency_revision');
      const source=await readVersion(tx,c,skillId,rev,inst,courseId);
      if(action==='versionDetail')return {revision:rev,item:G.summary(source),
        scope:'verified_historical_snapshot_not_current_publication'};
      if(action==='versionCompare'){
        const otherRev=input.compareRevision;
        if(!Number.isSafeInteger(otherRev)||otherRev<1||otherRev>previous.revision)
          throw Error('invalid_competency_revision');
        const target=await readVersion(tx,c,skillId,otherRev,inst,courseId);
        const fields=['kind','domain','title','description','outcomes','rubric',
          'levels','lessonIds','quizIds','prerequisiteIds','minimumEvidence',
          'passingScore','status','reviewerUid','decisionReason'];
        return {sourceRevision:rev,compareRevision:otherRev,
          changes:fields.filter(k=>JSON.stringify(source[k]??null)!==JSON.stringify(target[k]??null))
            .map(k=>({field:k,from:source[k]??null,to:target[k]??null})),
          scope:'audited_immutable_competency_version_comparison'};
      }
      // A restoration NEVER overwrites an approved skill or re-publishes a
      // removed dependency: it creates a fresh draft requiring two-person review.
      L.revision(input.expectedRevision,previous.revision);
      const newId=G.id(input.newCompetencyId);
      if(newId===skillId)throw Error('restore_requires_new_draft_id');
      if((await tx.get(c.skills.doc(newId))).exists)throw Error('clone_target_exists');
      const restored={...G.profile(source),competencyId:newId,courseId,
        institutionId:inst,ownerUid:auth.uid,reviewerUid:null,status:'draft',
        revision:1,restoredFromId:skillId,restoredFromRevision:rev};
      write(tx,c,restored,'restoreVersion',auth,serverTimestamp,true);
      return {status:'draft',revision:1,id:newId,sourceRevision:rev};
    }
    if(action==='clone'){
      if(!previous||role==='teacher'&&previous.ownerUid!==auth.uid)
        throw Error('competency_not_found');
      L.revision(input.expectedRevision,previous.revision);
      const newId=G.id(input.newCompetencyId);
      if(newId===skillId)throw Error('clone_id_must_differ');
      const occupied=await tx.get(c.skills.doc(newId));
      if(occupied.exists)throw Error('clone_target_exists');
      const newProfile=G.profile(previous);
      const next={...newProfile,competencyId:newId,courseId,institutionId:inst,
        ownerUid:auth.uid,reviewerUid:null,status:'draft',revision:1};
      write(tx,c,next,'clone',auth,serverTimestamp,true);
      return {status:'draft',revision:1,id:newId};
    }
    if(action==='save'){
      if(previous&&(previous.ownerUid!==auth.uid||!['draft','rejected'].includes(previous.status)))
        throw Error('competency_edit_locked');
      L.revision(input.expectedRevision,previous?.revision||0);
      const profile=G.profile(input.profile);
      if(profile.prerequisiteIds.includes(skillId))throw Error('competency_cycle');
      const next={...profile,institutionId:inst,courseId,competencyId:skillId,
        ownerUid:auth.uid,reviewerUid:null,status:'draft',revision:(previous?.revision||0)+1};
      write(tx,c,next,'save',auth,serverTimestamp,!previous);
      return {status:next.status,revision:next.revision};
    }
    if(!previous)throw Error('competency_not_found');
    L.revision(input.expectedRevision,previous.revision);
    let next,status;
    if(action==='submit'){
      if(previous.ownerUid!==auth.uid||!['draft','rejected'].includes(previous.status))throw Error('invalid_competency_transition');
      await links(tx,c,inst,courseId,previous,skillId);
      next={...previous,status:'submitted',revision:previous.revision+1};
    }else if(action==='approve'||action==='reject'){
      if(previous.status!=='submitted'||previous.ownerUid===auth.uid)throw Error('separation_of_duties');
      if(action==='approve')await links(tx,c,inst,courseId,previous,skillId);
      if(action==='reject'&&(!input.reason||String(input.reason).trim().length<8||String(input.reason).length>400))throw Error('decision_reason_required');
      next={...previous,status:action==='approve'?'published':'rejected',
        reviewerUid:auth.uid,revision:previous.revision+1,
        decisionReason:action==='reject'?String(input.reason).trim():''};
    }else if(action==='retirePropose'){
      if(previous.status!=='published'||previous.ownerUid!==auth.uid||previous.retirementPendingByUid)
        throw Error('invalid_competency_transition');
      next={...previous,retirementPendingByUid:auth.uid,revision:previous.revision+1};
    }else if(action==='retireDecide'){
      if(input.accept===true){
        const active=await tx.get(c.skills.where('prerequisiteIds','array-contains',skillId)
          .where('status','==','published').limit(1));
        if(active.size>0)throw Error('competency_has_dependents');
      }
      if(previous.status!=='published'||!previous.retirementPendingByUid||previous.retirementPendingByUid===auth.uid)
        throw Error('separation_of_duties');
      if(typeof input.accept!=='boolean')throw Error('invalid_competency_decision');
      next={...previous,status:input.accept?'retired':'published',
        retirementPendingByUid:null,reviewerUid:auth.uid,revision:previous.revision+1};
    }
    status=next.status;
    if(action==='approve'||action==='retireDecide'&&input.accept===true)
      await require('./academy_prerequisite_evidence_epoch.cjs').bump(
        tx,c.root,'',serverTimestamp);
    write(tx,c,next,action,auth,serverTimestamp,false);
    return {status,revision:next.revision};
  });
}
module.exports={run,context,record};
