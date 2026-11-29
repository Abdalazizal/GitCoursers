'use strict';
const S=require('./academy_lesson_studio_logic.cjs');
const U=require('./academy_units_logic.cjs');
const W=require('./academy_workflow_logic.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const Dept=require('./academy_department_enterprise_logic.cjs');
const DeptTx=require('./academy_department_enterprise_transaction.cjs');
const {saveCatalogDraft,decideCatalog}=require('./academy_workflow_transaction.cjs');
const Versions=require('./academy_lesson_versions.cjs');
function ctx(db,inst){const root=db.collection('institutions').doc(inst);
  return {root,catalog:root.collection('academy_catalog'),audit:root.collection('academy_audit')};}
async function authorization(tx,c,auth,courseId,write=false){
  const anc=await Course.courseAncestry(tx,c.root,c.root.id,courseId);
  const role=auth.token.role;
  if(role==='teacher'){
    if(anc.course.lastEditorUid!==auth.uid)throw Error('permission_denied');
  }else{
    const doc=await tx.get(c.root.collection('academy_department_access')
      .doc(DeptTx.accessKey(anc.department.recordId,auth.uid)));
    Dept.assertAccess(auth,doc.exists?doc.data():null,anc.department.recordId,write?'approve':'view');
  }
  return anc;
}
async function list({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth);const c=ctx(db,inst);
  const cursor=input.cursor===undefined||input.cursor===null?null:U.identifier(input.cursor);
  if(input.format!==undefined&&!['json','csv'].includes(input.format))
    throw Error('invalid_lesson_format');
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    let q=c.catalog.where('parentId','==',courseId).orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const page=await tx.get(q.limit(S.PAGE+1));
    const selected=page.docs.slice(0,S.PAGE);
    // All sibling types are inspected; never treat a mixed collection as a lesson.
    const rows=[];for(const doc of selected){const row=doc.data();
      if(row.institutionId!==inst||row.parentId!==courseId||row.recordId!==doc.id)
        throw Error('lesson_record_integrity_failed');
      if(row.type==='lesson')rows.push(S.check(row,doc.id,inst,courseId,anc.course));
    }
    const result={courseId,courseTitle:anc.course.title,
      courseRevision:anc.course.revision,
      units:anc.course.outline.map(v=>({id:v.id,title:v.title})),
      items:rows.map(S.overview),pageMetrics:S.metrics(rows),
      nextCursor:page.size>S.PAGE?selected.at(-1).id:null,hasMore:page.size>S.PAGE,
      scope:'staff_lesson_catalog_page_not_all_course_lessons'};
    if(input.format==='csv')result.csv=S.csv(rows);
    return result;
  });
}
async function portfolio({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth),c=ctx(db,inst);
  if(input.format!==undefined&&!['summary','csv'].includes(input.format))
    throw Error('invalid_lesson_format');
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    const page=await tx.get(c.catalog.where('parentId','==',courseId).limit(301));
    if(page.size>300)throw Error('lesson_portfolio_limit_reached');
    const rows=[];
    for(const doc of page.docs){
      const row=doc.data();
      if(row.recordId!==doc.id||row.parentId!==courseId||row.institutionId!==inst)
        throw Error('lesson_record_integrity_failed');
      if(row.type==='lesson')rows.push(S.check(row,doc.id,inst,courseId,anc.course));
    }
    const summary=S.metrics(rows);
    const byUnit=new Map(anc.course.outline.map(unit=>[unit.id,{unitId:unit.id,
      title:unit.title,totalLessons:0,published:0,drafts:0,submitted:0,
      plannedSeconds:0,contentBlocks:0}]));
    for(const row of rows){if(!row.unitId)continue;
      const group=byUnit.get(row.unitId);
      if(!group)throw Error('lesson_unit_missing');
      group.totalLessons++;group[row.status==='draft'?'drafts':row.status]++;
      group.plannedSeconds+=row.durationSeconds;
      group.contentBlocks+=row.contentBlocks.length;
    }
    const response={summary,byUnit:[...byUnit.values()],courseId,
      inspectedRecords:page.size,complete:true,maxSupportedRecords:300,
      scope:'staff_complete_lessons_portfolio_up_to_300_catalog_records_not_student_results'};
    if(input.format==='csv')response.csv=S.csv(rows);
    return response;
  });
}
async function qualityPage({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth),c=ctx(db,inst);
  const cursor=input.cursor==null?null:U.identifier(input.cursor);
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    let q=c.catalog.where('parentId','==',courseId).orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const page=await tx.get(q.limit(S.PAGE+1)),selected=page.docs.slice(0,S.PAGE);
    const rows=[];
    for(const doc of selected){const row=doc.data();
      if(row.recordId!==doc.id||row.parentId!==courseId||row.institutionId!==inst)
        throw Error('lesson_record_integrity_failed');
      if(row.type!=='lesson')continue;
      S.check(row,doc.id,inst,courseId,anc.course);
      const issues=S.contentChecks(row,anc.course);
      // Validate currently referenced prerequisites without trusting a UI
      // percentage. This is a quality snapshot, not student access control.
      for(const dependencyId of row.prerequisites){
        const snap=await tx.get(c.catalog.doc(dependencyId));
        const dep=snap.exists?snap.data():null;
        if(!dep||dep.type!=='lesson'||dep.recordId!==dependencyId||
          dep.institutionId!==inst||dep.parentId!==courseId||
          dep.status!=='published'||dep.unitId!==row.unitId||
          dep.sequence>=row.sequence)issues.push('invalid_lesson_prerequisite');
      }
      rows.push({lessonId:row.recordId,title:row.title,status:row.status,
        ready:issues.length===0,issues});
    }
    return {items:rows,needsAttention:rows.filter(r=>!r.ready).length,
      nextCursor:page.size>S.PAGE?selected.at(-1).id:null,
      hasMore:page.size>S.PAGE,
      scope:'staff_lesson_quality_page_no_external_link_availability_claim'};
  });
}
async function detail({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth),id=U.identifier(input.lessonId);
  const c=ctx(db,inst);
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    const doc=await tx.get(c.catalog.doc(id));
    const row=S.check(doc.exists?doc.data():null,id,inst,courseId,anc.course);
    return {lesson:{...S.overview(row),prerequisites:row.prerequisites,
        contentBlocks:row.contentBlocks},courseRevision:anc.course.revision,
      scope:'staff_lesson_detail_authorized'};
  });
}
async function preview({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth);const c=ctx(db,inst);
  const inputLesson=input.lesson;
  if(!inputLesson||typeof inputLesson!=='object'||Array.isArray(inputLesson)||
    JSON.stringify(inputLesson).length>63000)throw Error('invalid_lesson_preview');
  const recordId=U.identifier(inputLesson.recordId);
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    const current=await tx.get(c.catalog.doc(recordId));
    const previous=current.exists?
      S.check(current.data(),recordId,inst,courseId,anc.course):null;
    if(inputLesson.expectedRevision!==(previous?.revision||0))
      throw Error('revision_conflict');
    const draft={...inputLesson,institutionId:inst,parentId:courseId,type:'lesson'};
    const issues=S.contentChecks(draft,anc.course);
    // All reads before responses, consistent preflight; authoritative save rechecks.
    if(!issues.length){
      const siblings=await tx.get(c.catalog.where('parentId','==',courseId).limit(301));
      if(siblings.size>300)issues.push('lesson_index_limit');
      else if(siblings.docs.some(d=>d.id!==recordId&&d.data()?.type==='lesson'&&
        d.data().unitId===draft.unitId&&d.data().sequence===draft.sequence))
        issues.push('duplicate_lesson_sequence');
      for(const id of draft.prerequisites||[]){
        const dep=await tx.get(c.catalog.doc(id)),row=dep.exists?dep.data():null;
        if(!row||row.type!=='lesson'||row.status!=='published'||
          row.institutionId!==inst||row.parentId!==courseId||
          row.unitId!==draft.unitId||row.sequence>=draft.sequence)
          issues.push('invalid_lesson_prerequisite');
      }
    }
    return {valid:issues.length===0,issues,
      draftRevision:previous?.revision||0,courseRevision:anc.course.revision,
      scope:'read_only_preview_final_save_and_review_recheck_all_constraints'};
  });
}
function authorizedDb(db,ctx,auth,courseId,lessonId=null){
  // The existing catalog governance runs inside THE SAME transaction as live
  // department authorization. Avoid two-step preflight/write permission races.
  return {collection:name=>db.collection(name),runTransaction:async callback=>
    db.runTransaction(async tx=>{
      await authorization(tx,ctx,auth,courseId,true);
      if(lessonId){
        const snapshot=await tx.get(ctx.catalog.doc(lessonId));
        const row=snapshot.exists?snapshot.data():null;
        if(!row||row.institutionId!==ctx.root.id||row.type!=='lesson'||
          row.parentId!==courseId)throw Error('lesson_not_found');
      }
      return callback(tx);
    })};
}
async function save({db,input,auth,serverTimestamp=()=>null}){
  const {inst,courseId}=S.actor(input,auth),id=U.identifier(input.lesson?.recordId);
  const c=ctx(db,inst),data=input.lesson;
  if(!data||typeof data!=='object'||Array.isArray(data)||
    JSON.stringify(data).length>63000)throw Error('invalid_lesson_payload');
  if(data.parentId!==undefined&&data.parentId!==courseId)
    throw Error('completion_parent_migration_required');
  return saveCatalogDraft({db:authorizedDb(db,c,auth,courseId),auth,
    serverTimestamp,input:{...data,institutionId:inst,recordId:id,
      type:'lesson',parentId:courseId}});
}
async function decide({db,input,auth,serverTimestamp=()=>null}){
  const {inst,courseId}=S.actor(input,auth),id=U.identifier(input.lessonId);
  if(!['submit','approve','reject'].includes(input.decision))
    throw Error('invalid_lesson_decision');
  const c=ctx(db,inst);
  return decideCatalog({db:authorizedDb(db,c,auth,courseId,id),auth,
    serverTimestamp,input:{institutionId:inst,recordId:id,
      action:input.decision,expectedRevision:input.expectedRevision}});
}
async function clone({db,input,auth,serverTimestamp=()=>null}){
  const {inst,courseId}=S.actor(input,auth),lessonId=U.identifier(input.lessonId),
    newLessonId=U.identifier(input.newLessonId);
  if(lessonId===newLessonId)throw Error('clone_id_must_differ');
  const c=ctx(db,inst);
  // Source revision, delegated access, target ID uniqueness and the new audit
  // are ALL read/written in the same transaction. Never clone a changing source.
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId,true);
    const snap=await tx.get(c.catalog.doc(lessonId));
    const lesson=S.check(snap.exists?snap.data():null,lessonId,inst,courseId,anc.course);
    if(input.expectedSourceRevision!==lesson.revision)throw Error('revision_conflict');
    const target=await tx.get(c.catalog.doc(newLessonId));
    if(target.exists)throw Error('clone_target_exists');
    const data={title:`${lesson.title.slice(0,171)} - نسخة`,
      description:lesson.description,unitId:lesson.unitId,sequence:0,
      durationSeconds:lesson.durationSeconds,prerequisites:[],
      contentBlocks:lesson.contentBlocks};
    // Existing institutional workflow reuses this transaction rather than
    // starting a second transaction vulnerable to source-revision races.
    const bridged={collection:name=>db.collection(name),runTransaction:cb=>cb(tx)};
    const result=await saveCatalogDraft({db:bridged,auth,serverTimestamp,
      input:{institutionId:inst,recordId:newLessonId,type:'lesson',parentId:courseId,
        expectedRevision:0,...data}});
    return {...result,id:newLessonId,
      scope:'atomic_unpublished_lesson_draft_requires_manual_sequence_and_review'};
  });
}
async function history({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth),lessonId=U.identifier(input.lessonId);
  const cursor=input.cursor==null?null:U.identifier(input.cursor);
  const c=ctx(db,inst);
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    const snap=await tx.get(c.catalog.doc(lessonId));
    S.check(snap.exists?snap.data():null,lessonId,inst,courseId,anc.course);
    let q=c.audit.where('recordId','==',lessonId).orderBy('__name__');
    if(cursor)q=q.startAfter(cursor);
    const page=await tx.get(q.limit(S.HISTORY_PAGE+1));
    const selected=page.docs.slice(0,S.HISTORY_PAGE);
    return {items:selected.map(d=>S.auditRow(d.data(),d.id,inst,lessonId)),
      nextCursor:page.size>S.HISTORY_PAGE?selected.at(-1).id:null,
      hasMore:page.size>S.HISTORY_PAGE,
      scope:'catalog_event_log_not_restorable_historical_snapshots'};
  });
}
/** Exact immutable revisions only. Missing versions of a legacy lesson are
 * explicitly unavailable, never reconstructed from the current document. */
async function versions({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth),id=U.identifier(input.lessonId),c=ctx(db,inst);
  const limit=15;
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    const snap=await tx.get(c.catalog.doc(id));
    const current=S.check(snap.exists?snap.data():null,id,inst,courseId,anc.course);
    const end=input.beforeRevision==null?current.revision:input.beforeRevision;
    if(!Number.isSafeInteger(end)||end<1||end>current.revision)
      throw Error('invalid_lesson_version_cursor');
    const items=[];
    for(let n=end;n>=Math.max(1,end-limit+1);n--){
      const ref=c.root.collection('academy_lesson_versions').doc(Versions.key(id,n));
      const rev=await tx.get(ref);
      if(rev.exists){const row=Versions.check(rev.data(),ref.id,inst,courseId,id,n);
        items.push({revision:n,status:row.body.status,action:row.action,
          title:row.body.title,digest:row.bodyDigest,available:true});
      }else items.push({revision:n,available:false,reason:'legacy_snapshot_not_available'});
    }
    return {items,nextBeforeRevision:end-limit>=1?end-limit:null,
      scope:'staff_immutable_versions_no_reconstruction_of_missing_legacy_revisions'};
  });
}
async function versionDetail({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth),id=U.identifier(input.lessonId),c=ctx(db,inst);
  const number=input.versionRevision;
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    const snap=await tx.get(c.catalog.doc(id));
    const current=S.check(snap.exists?snap.data():null,id,inst,courseId,anc.course);
    if(!Number.isSafeInteger(number)||number<1||number>current.revision)
      throw Error('invalid_lesson_version');
    const ref=c.root.collection('academy_lesson_versions').doc(Versions.key(id,number));
    const hist=await tx.get(ref);
    if(!hist.exists)throw Error('lesson_historical_snapshot_unavailable');
    const row=Versions.check(hist.data(),ref.id,inst,courseId,id,number);
    return {version:row.body,revision:number,action:row.action,
      changedFields:Versions.changes(row.body,Versions.content(current)),
      currentRevision:current.revision,
      scope:'staff_historical_curriculum_snapshot_not_student_marks'};
  });
}
async function restoreVersion({db,input,auth,serverTimestamp=()=>null}){
  const {inst,courseId}=S.actor(input,auth),id=U.identifier(input.lessonId),c=ctx(db,inst);
  const number=input.versionRevision;
  if(!Number.isSafeInteger(number)||number<1||
     !Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<1||
     typeof input.reason!=='string'||input.reason.trim().length<8||input.reason.length>400)
    throw Error('lesson_restore_reason_and_revision_required');
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId,true);
    const snap=await tx.get(c.catalog.doc(id));
    const current=S.check(snap.exists?snap.data():null,id,inst,courseId,anc.course);
    if(current.revision!==input.expectedRevision)throw Error('revision_conflict');
    if(number>current.revision)throw Error('invalid_lesson_version');
    const ref=c.root.collection('academy_lesson_versions').doc(Versions.key(id,number));
    const old=await tx.get(ref);
    if(!old.exists)throw Error('lesson_historical_snapshot_unavailable');
    const row=Versions.check(old.data(),ref.id,inst,courseId,id,number);
    if(row.body.parentId!==current.parentId||row.body.type!=='lesson')
      throw Error('lesson_historical_parent_mismatch');
    // Read the old revision in the outer transaction; the original workflow
    // performs the final authorization, course/lesson/dependency/version checks
    // and writes all snapshots/audits within this SAME transaction.
    const restored={recordId:id,institutionId:inst,parentId:courseId,type:'lesson',
      expectedRevision:input.expectedRevision,title:row.body.title,
      description:row.body.description||'',metadata:row.body.metadata||{},
      unitId:row.body.unitId||'',sequence:row.body.sequence||0,
      durationSeconds:row.body.durationSeconds||0,
      prerequisites:row.body.prerequisites||[],contentBlocks:row.body.contentBlocks||[]};
    if(Versions.changes(Versions.content(current),row.body).length===0)
      throw Error('lesson_restore_no_changes');
    const bridged={collection:name=>db.collection(name),runTransaction:cb=>cb(tx)};
    const result=await saveCatalogDraft({db:bridged,auth,serverTimestamp,input:restored});
    const change=Versions.changes(Versions.content(current),row.body);
    tx.create(c.root.collection('academy_lesson_restore_audit').doc(),{
      institutionId:inst,courseId,lessonId:id,actorUid:auth.uid,
      sourceRevision:number,previousRevision:current.revision,
      resultingRevision:result.revision,reason:input.reason.trim(),
      originalDigest:row.bodyDigest,changedFields:change,at:serverTimestamp()});
    return {...result,sourceRevision:number,changedFields:change,
      scope:'new_reviewable_draft_restored_via_original_catalog_governance'};
  });
}
async function impact({db,input,auth}){
  const {inst,courseId}=S.actor(input,auth),lessonId=U.identifier(input.lessonId);
  const c=ctx(db,inst);
  return db.runTransaction(async tx=>{
    const anc=await authorization(tx,c,auth,courseId);
    const snap=await tx.get(c.catalog.doc(lessonId));
    const lesson=S.check(snap.exists?snap.data():null,lessonId,inst,courseId,anc.course);
    const sources=[
      ['dependentLessons',c.catalog.where('prerequisites','array-contains',lessonId)],
      ['assignments',c.root.collection('academy_training_assignments').where('lessonId','==',lessonId)],
      ['quizzes',c.root.collection('academy_practice_quizzes').where('lessonId','==',lessonId)],
      ['assets',c.root.collection('academy_lesson_assets').where('lessonId','==',lessonId)],
    ];
    const counters={};let partial=false;
    for(const [name,query] of sources){
      const page=await tx.get(query.limit(S.IMPACT_LIMIT+1));
      if(page.size>S.IMPACT_LIMIT)partial=true;
      counters[name]=page.docs.slice(0,S.IMPACT_LIMIT).filter(d=>{
        const r=d.data();return r.institutionId===inst &&
          (name==='dependentLessons'?r.type==='lesson'&&r.parentId===courseId:
            r.lessonId===lessonId);
      }).length;
    }
    return {lesson:S.overview(lesson),linkedRecords:counters,
      complete:!partial,limitPerSource:S.IMPACT_LIMIT,
      caution:'snapshot_only_external_content_and_other_indexes_may_exist',
      scope:'staff_lesson_impact_preview_not_a_safe_deletion_authorization'};
  });
}
module.exports={ctx,authorization,authorizedDb,list,portfolio,qualityPage,detail,preview,save,decide,clone,history,impact,versions,versionDetail,restoreVersion};
