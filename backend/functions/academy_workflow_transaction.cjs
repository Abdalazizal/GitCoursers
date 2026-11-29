'use strict';
const crypto=require('node:crypto');
const Batch=require('./academy_completion_batch_logic.cjs');
const Availability=require('./academy_unit_availability_logic.cjs');
const Versions=require('./academy_lesson_versions.cjs');
/** Firestore adapter for institution catalog authoring. All reads that decide
 * ancestry/children and both writes happen inside one transaction. */
const {planEdit,planDecision,auditEvent,assertActor,requiredParentType,
  assertPublishedParent,assertNoPublishedChildren}=require('./academy_workflow_logic.cjs');
const {counter:admissionCounter}=require('./academy_program_admissions_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const INST=/^[A-Za-z0-9_-]{3,80}$/;
function refs(db,institutionId,recordId) {
  if(!INST.test(institutionId||'') || !ID.test(recordId||''))
    throw new Error('invalid_identifier');
  const root=db.collection('institutions').doc(institutionId);
  return {root,record:root.collection('academy_catalog').doc(recordId)};
}
async function publishedParent(tx,root,next) {
  if(!requiredParentType(next.type))return;
  const parent=await tx.get(root.collection('academy_catalog').doc(next.parentId));
  const parentRow=parent.exists?parent.data():null;
  assertPublishedParent(next.type,parentRow,next.institutionId,next.parentId);
  if(next.type==='course'||next.type==='lesson'){
    // Revalidate the entire ancestry, not just the immediate programme.
    await publishedParent(tx,root,parentRow);
  }
  if(next.type==='discipline' && next.departmentId) {
    await publishedDepartment(tx,root,next.departmentId,next.parentId,next.institutionId);
  }
  // A published specialization alone is insufficient when its field was
  // withdrawn through a legacy workflow or an out-of-band administrative write.
  if(next.type==='track' || next.type==='program') {
    let specialization=parentRow;
    if(next.type==='program') {
      if(!ID.test(parentRow.parentId||''))throw new Error('parent_not_published');
      const snapshot=await tx.get(root.collection('academy_catalog').doc(parentRow.parentId));
      specialization=snapshot.exists?snapshot.data():null;
    }
    if(!specialization || specialization.type!=='discipline'||
        specialization.status!=='published'||
        specialization.institutionId!==next.institutionId||
        (next.type==='program'&&specialization.recordId!==parentRow.parentId)||
        !ID.test(specialization.parentId||''))throw new Error('parent_not_published');
    const field=await tx.get(root.collection('academy_catalog').doc(specialization.parentId));
    assertPublishedParent('discipline',field.exists?field.data():null,
      next.institutionId,specialization.parentId);
    if(specialization.departmentId) {
      await publishedDepartment(tx,root,specialization.departmentId,
        specialization.parentId,next.institutionId);
    }
  }
}
async function assertLessonCoherence(tx,root,next,requireReady=false) {
  if(next.type!=='lesson')return;
  const courseSnapshot=await tx.get(root.collection('academy_catalog').doc(next.parentId));
  const course=courseSnapshot.exists?courseSnapshot.data():null;
  if(!course||course.type!=='course'||course.status!=='published'||
      course.institutionId!==next.institutionId)throw new Error('parent_not_published');
  if((requireReady||next.unitId) && !course.outline?.some(unit=>unit.id===next.unitId))
    throw new Error('lesson_unit_not_found');
  if(requireReady && (!next.sequence||!next.durationSeconds||!next.contentBlocks?.length))
    throw new Error('lesson_not_ready');
  // V6.41.4: targeted query checks the exact candidate slot regardless of
  // the total number of siblings. The reserve document remains the atomic
  // guard against concurrent saves. The query also protects legacy lessons
  // created before deterministic reservation documents existed.
  if(next.unitId&&next.sequence){
    const matches=await tx.get(root.collection('academy_catalog')
      .where('parentId','==',next.parentId)
      .where('type','==','lesson')
      .where('unitId','==',next.unitId)
      .where('sequence','==',next.sequence).limit(2));
    for(const item of matches.docs){
      const row=item.data();
      if(row.recordId!==item.id||row.institutionId!==next.institutionId||
          row.parentId!==next.parentId||row.type!=='lesson'||
          row.unitId!==next.unitId||row.sequence!==next.sequence)
        throw new Error('lesson_index_integrity_failed');
      if(row.recordId!==next.recordId)
        throw new Error('duplicate_lesson_sequence');
    }
  }
  for(const dependencyId of next.prerequisites){
    const snapshot=await tx.get(root.collection('academy_catalog').doc(dependencyId));
    const row=snapshot.exists?snapshot.data():null;
    if(!row||row.type!=='lesson'||row.institutionId!==next.institutionId||
        row.parentId!==next.parentId||row.unitId!==next.unitId||
        row.status!=='published'||row.sequence>=next.sequence||!next.sequence)
      throw new Error('invalid_lesson_prerequisite');
  }
}
function lessonKey(row) {
  if(!row||row.type!=='lesson'||!row.unitId||!row.sequence)return null;
  return crypto.createHash('sha256')
    .update(`${row.parentId}|${row.unitId}|${row.sequence}`).digest('hex');
}
async function planLessonKey(tx,root,next,previous) {
  if(next.type!=='lesson')return ()=>{};
  const desired=lessonKey(next),prior=lessonKey(previous);
  const collection=root.collection('academy_lesson_unique_keys');
  const refs=new Map();
  for(const key of new Set([desired,prior].filter(Boolean))){
    const ref=collection.doc(key),snapshot=await tx.get(ref);
    const data=snapshot.exists?snapshot.data():null;
    if(key===desired&&data&&data.recordId!==next.recordId)
      throw new Error('duplicate_lesson_sequence');
    refs.set(key,{ref,data});
  }
  return ()=>{
    if(prior&&prior!==desired&&refs.get(prior).data?.recordId===next.recordId)
      tx.delete(refs.get(prior).ref);
    if(desired&&!refs.get(desired).data)
      tx.create(refs.get(desired).ref,{recordId:next.recordId,
        courseId:next.parentId,unitId:next.unitId,sequence:next.sequence});
  };
}
async function assertCourseUnitsNotRequired(tx,root,next,previous) {
  if(next.type!=='course'||!previous||previous.type!=='course')return;
  const currentIds=new Set((next.outline||[]).map(unit=>unit.id));
  const removed=(previous.outline||[]).map(unit=>unit.id).filter(id=>!currentIds.has(id));
  if(!removed.length)return;
  // Policy cleanup requires the independently reviewed units control workflow.
  for(const unitId of removed){
    const ps=await tx.get(root.collection('academy_unit_access_policies').doc(
      Availability.key(next.recordId,unitId)));
    if(ps.exists)throw new Error('unit_policy_requires_governed_removal');
  }
  const linked=await tx.get(root.collection('academy_catalog')
    .where('parentId','==',next.recordId).limit(301));
  if(linked.size>300)throw new Error('unit_lesson_index_limit');
  if(linked.docs.some(item=>{
    const row=item.data();
    return row.type==='lesson'&&row.institutionId===next.institutionId&&
      removed.includes(row.unitId);
  }))throw new Error('unit_has_linked_lessons');
}
async function assertLessonNotRequired(tx,root,previous) {
  if(previous?.type!=='lesson'||previous.status!=='published')return;
  const dependents=await tx.get(root.collection('academy_catalog')
    .where('prerequisites','array-contains',previous.recordId).limit(301));
  if(dependents.size>300||dependents.docs.some(item=>{
    const row=item.data();
    return row.type==='lesson'&&row.status==='published'&&
      row.institutionId===previous.institutionId;
  }))throw new Error('published_lesson_dependents');
}
async function publishedDepartment(tx,root,departmentId,fieldId,institutionId) {
  if(!ID.test(departmentId||''))throw new Error('department_not_published');
  const snapshot=await tx.get(root.collection('academy_catalog').doc(departmentId));
  const row=snapshot.exists?snapshot.data():null;
  if(!row || row.type!=='department' || row.status!=='published' ||
      row.parentId!==fieldId || row.institutionId!==institutionId ||
      row.recordId!==departmentId)throw new Error('department_not_published');
}
function departmentKey(value) {
  return (value||'').trim().toLocaleLowerCase('ar').normalize('NFKC')
    .replace(/[\u064B-\u065F\u0670\u0640]/g,'')
    .replace(/[أإآٱ]/g,'ا').replace(/ى/g,'ي').replace(/ة/g,'ه')
    .replace(/\s+/g,' ');
}
async function assertUniqueDepartment(tx,root,next) {
  if(next.type!=='department')return;
  // Query under the same field so two departments cannot claim the same
  // code or title, even when both are still drafts.
  const siblings=await tx.get(root.collection('academy_catalog')
    .where('parentId','==',next.parentId).limit(301));
  if(siblings.size>300)throw new Error('department_index_limit');
  for(const doc of siblings.docs) {
    const row=doc.data();
    if(row.type!=='department' || row.recordId===next.recordId)continue;
    if(departmentKey(row.title)===departmentKey(next.title))
      throw new Error('duplicate_department_title');
    if(next.departmentCode && row.departmentCode &&
        departmentKey(row.departmentCode)===departmentKey(next.departmentCode))
      throw new Error('duplicate_department_code');
  }
}
async function assertUniqueCourse(tx,root,next) {
  if(next.type!=='course')return;
  const siblings=await tx.get(root.collection('academy_catalog')
    .where('parentId','==',next.parentId).limit(301));
  if(siblings.size>300)throw new Error('course_index_limit');
  for(const doc of siblings.docs){
    const row=doc.data();
    if(row.type!=='course'||row.recordId===next.recordId)continue;
    if(departmentKey(row.title)===departmentKey(next.title))
      throw new Error('duplicate_course_title');
    if(next.courseCode&&row.courseCode&&
        row.courseCode.toLowerCase()===next.courseCode.toLowerCase())
      throw new Error('duplicate_course_code');
  }
}
function courseKeys(row) {
  if(!row || row.type!=='course')return [];
  const values=[['title',departmentKey(row.title)]];
  if(row.courseCode) values.push(['code',row.courseCode.trim().toLowerCase()]);
  return values.map(([kind,value])=>`${kind}_${crypto.createHash('sha256')
    .update(`${row.parentId}|${value}`).digest('hex')}`);
}
async function planCourseKeys(tx,root,next,previous) {
  if(next.type!=='course')return ()=>{};
  const desired=new Set(courseKeys(next));
  const prior=new Set(courseKeys(previous));
  const collection=root.collection('academy_course_unique_keys');
  const snapshots=new Map();
  for(const key of new Set([...desired,...prior])){
    const ref=collection.doc(key);
    const snap=await tx.get(ref);
    const existing=snap.exists?snap.data():null;
    if(desired.has(key)&&existing&&existing.recordId!==next.recordId)
      throw new Error(key.startsWith('code_')?'duplicate_course_code':'duplicate_course_title');
    snapshots.set(key,{ref,existing});
  }
  // The callback is applied after all other transaction reads, because
  // Firestore forbids reading after a transaction write.
  return ()=>{
    for(const key of prior){
      if(!desired.has(key)){
        const {ref,existing}=snapshots.get(key);
        if(existing?.recordId===next.recordId)tx.delete(ref);
      }
    }
    for(const key of desired){
      const {ref,existing}=snapshots.get(key);
      if(!existing)tx.create(ref,{recordId:next.recordId,
        programId:next.parentId,kind:key.split('_')[0]});
    }
  };
}
async function saveCatalogDraft({db,input,auth,serverTimestamp}) {
  const {root,record}=refs(db,input.institutionId,input.recordId);
  return db.runTransaction(async tx=>{
    const snap=await tx.get(record);
    const previous=snap.exists?snap.data():null;
    const next=planEdit(auth,input,previous);
    if(next.type==='lesson'&&previous?.lessonVisibility){
      next.lessonVisibility=previous.lessonVisibility;
      next.lessonVisibilityRevision=previous.lessonVisibilityRevision;
      next.lessonVisibilityRequestId=previous.lessonVisibilityRequestId;
    }
    if(next.type==='course'&&previous?.unitAccess){
      next.unitAccess=previous.unitAccess;
      next.outlinePrivacy=previous.outlinePrivacy||'public';
    }
    // Moving an existing lesson/course between parents would leave earlier
    // completion snapshots attached to the old parent. Require a separately
    // audited migration instead of an ordinary catalog edit.
    if(previous&&['lesson','course'].includes(previous.type)&&
      previous.parentId!==next.parentId)
      throw new Error('completion_parent_migration_required');
    if(next.type==='course'&&previous?.unitAccess){
      for(let n=0;n<next.outline.length;n++){
        const unit=next.outline[n],gate=previous.unitAccess[unit.id];
        if(gate?.requiresPrevious&&(n===0||gate.previousUnitId!==next.outline[n-1].id))
          throw Error('unit_plan_breaks_prerequisites');
      }
      if(Object.keys(previous.unitAccess).some(id=>!next.outline.some(unit=>unit.id===id)))
        throw Error('unit_policy_requires_governed_removal');
    }
    await publishedParent(tx,root,next);
    await assertCourseUnitsNotRequired(tx,root,next,previous);
    await assertUniqueDepartment(tx,root,next);
    await assertUniqueCourse(tx,root,next);
    const applyCourseKeys=await planCourseKeys(tx,root,next,previous);
    await assertLessonCoherence(tx,root,next);
    if(next.type==='lesson'&&next.unitId){
      const policyRef=root.collection('academy_unit_access_policies').doc(
        Availability.key(next.parentId,next.unitId));
      const ps=await tx.get(policyRef);
      const policy=ps.exists?Availability.checkPolicy(ps.data(),next.parentId,
        next.unitId,next.institutionId):null;
      next.unitGate=Availability.gateSnapshot(policy);
    }
    const applyLessonKey=await planLessonKey(tx,root,next,previous);
    await assertLessonNotRequired(tx,root,previous);
    const changedCourseId=next.type==='lesson'?next.parentId:
      next.type==='course'?next.recordId:null;
    const changedCourseEpoch=changedCourseId?
      await Batch.getEpoch(tx,root,changedCourseId):null;
    if(previous?.type==='program') {
      // Saving a published programme makes it a draft. With active applications,
      // that would silently orphan admissions, so require a dedicated migration.
      const admission=await tx.get(root.collection('academy_program_admissions')
        .doc(input.recordId));
      if(admissionCounter(admission.exists?admission.data():null,input.recordId,
        input.institutionId).activeCount>0)
        throw new Error('program_has_active_applications');
    }
    if(previous?.status==='published') {
      const children=await tx.get(root.collection('academy_catalog')
        .where('parentId','==',input.recordId).limit(301));
      if(children.size>300)throw new Error('published_children');
      assertNoPublishedChildren(children.docs.map(doc=>doc.data()));
      // Specializations keep their legacy field parent for verified evidence,
      // and use departmentId as an optional second institutional link.
      if(previous.type==='department') {
        const affiliated=await tx.get(root.collection('academy_catalog')
          .where('departmentId','==',input.recordId).limit(301));
        if(affiliated.size>300)throw new Error('published_children');
        assertNoPublishedChildren(affiliated.docs.map(doc=>doc.data()));
      }
    }
    const applyVersion=await Versions.plan(tx,root,previous,next,auth.uid,'edit');
    applyCourseKeys();
    applyLessonKey();
    applyVersion();
    tx.set(record,{...next,updatedAt:serverTimestamp()});
    tx.create(root.collection('academy_audit').doc(),
      {...auditEvent('edit',auth.uid,previous,next),at:serverTimestamp()});
    if(changedCourseId)Batch.writeEpoch(tx,root,changedCourseId,null,changedCourseEpoch);
    return {revision:next.revision,status:next.status};
  });
}
async function decideCatalog({db,input,auth,serverTimestamp}) {
  const {root,record}=refs(db,input.institutionId,input.recordId);
  return db.runTransaction(async tx=>{
    const snap=await tx.get(record);
    if(!snap.exists)throw new Error('not_found');
    const previous=snap.data();
    assertActor(auth,input.institutionId,'edit');
    const next=planDecision(auth,input,previous);
    let applyCourseKeys=()=>{};
    let applyLessonKey=()=>{};
    if(input.action==='approve') {
      await publishedParent(tx,root,next);
      await assertUniqueDepartment(tx,root,next);
      await assertUniqueCourse(tx,root,next);
      applyCourseKeys=await planCourseKeys(tx,root,next,previous);
      await assertLessonCoherence(tx,root,next,true);
      if(next.type==='lesson'){
        const ps=await tx.get(root.collection('academy_unit_access_policies').doc(
          Availability.key(next.parentId,next.unitId)));
        const policy=ps.exists?Availability.checkPolicy(ps.data(),next.parentId,
          next.unitId,next.institutionId):null;
        next.unitGate=Availability.gateSnapshot(policy);
      }
      applyLessonKey=await planLessonKey(tx,root,next,previous);
    }
    const changedCourseId=next.type==='lesson'?next.parentId:
      next.type==='course'?next.recordId:null;
    const changedCourseEpoch=changedCourseId?
      await Batch.getEpoch(tx,root,changedCourseId):null;
    const applyVersion=await Versions.plan(tx,root,previous,next,auth.uid,input.action);
    applyCourseKeys();
    applyLessonKey();
    applyVersion();
    tx.update(record,{status:next.status,revision:next.revision,
      lastReviewerUid:next.lastReviewerUid,
      ...(next.type==='lesson'&&input.action==='approve'?{unitGate:next.unitGate}:{}),
      updatedAt:serverTimestamp()});
    tx.create(root.collection('academy_audit').doc(),
      {...auditEvent(input.action,auth.uid,previous,next),at:serverTimestamp()});
    if(changedCourseId)Batch.writeEpoch(tx,root,changedCourseId,null,changedCourseEpoch);
    return {revision:next.revision,status:next.status};
  });
}
module.exports={saveCatalogDraft,decideCatalog,publishedParent};
