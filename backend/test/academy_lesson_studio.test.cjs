'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const crypto=require('node:crypto');
const S=require('../functions/academy_lesson_studio_logic.cjs');
const T=require('../functions/academy_lesson_studio_transaction.cjs');
const D=require('../functions/academy_department_enterprise_transaction.cjs');
const I='school_01',root=`institutions/${I}`;
const auth=(uid,role)=>({uid,token:{institutionId:I,role,email_verified:true}});
const teacher=auth('teacher_1','teacher'),admin=auth('admin_1','admin'),
  otherTeacher=auth('teacher_2','teacher'),student=auth('student_1','student'),
  unauthorized=auth('admin_2','admin');
class Query{
  constructor(path,filters=[],cursor=null,n=Infinity){Object.assign(this,{path,filters,cursor,n,isQuery:true});}
  where(field,op,value){return new Query(this.path,[...this.filters,{field,op,value}],this.cursor,this.n);}
  orderBy(field){if(field!=='__name__')throw Error('unexpected_order');return this;}
  startAfter(value){return new Query(this.path,this.filters,value,this.n);}
  limit(n){return new Query(this.path,this.filters,this.cursor,n);}
}
class DB{
  constructor(){this.docs=new Map();this.auto=0;this.abort=false;}
  collection(path){return {doc:(id)=>this.doc(`${path}/${id||`auto_${++this.auto}`}`),
    where:(f,o,v)=>new Query(path).where(f,o,v)};}
  doc(path){return {path,id:path.split('/').at(-1),collection:name=>this.collection(path+'/'+name)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  at(path){return this.docs.get(path);}
  async runTransaction(f){
    const writes=[];
    const tx={get:async ref=>{
      if(ref.isQuery){const docs=[...this.docs.entries()].filter(([path,row])=>
        path.startsWith(ref.path+'/')&&!path.slice(ref.path.length+1).includes('/')&&
        ref.filters.every(f=>f.op==='=='?row[f.field]===f.value:
          f.op==='array-contains'&&Array.isArray(row[f.field])&&row[f.field].includes(f.value))&&
        (!ref.cursor||path.split('/').at(-1)>ref.cursor))
        .sort((a,b)=>a[0].localeCompare(b[0])).slice(0,ref.n)
        .map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
        return {docs,size:docs.length};
      }
      const row=this.docs.get(ref.path);return row?
        {exists:true,data:()=>structuredClone(row)}:{exists:false};
    },create:(ref,row)=>writes.push(['create',ref.path,row]),
      update:(ref,row)=>writes.push(['update',ref.path,row]),
      set:(ref,row)=>writes.push(['set',ref.path,row]),
      delete:(ref)=>writes.push(['delete',ref.path])};
    const result=await f(tx);if(this.abort)throw Error('aborted');
    for(const [op,path] of writes)if(op==='create'&&this.docs.has(path))throw Error('already_exists');
    for(const [op,path,row] of writes){if(op==='delete')this.docs.delete(path);
      else this.docs.set(path,op==='update'?{...this.docs.get(path),...row}:structuredClone(row));}
    return result;
  }
}
function fixture(lessons=3){const db=new DB(),common={institutionId:I,status:'published',revision:4};
  for(const [id,type,parentId,extra] of [
    ['field_1','field',null,{}],['dept_1','department','field_1',{}],
    ['spec_1','discipline','field_1',{departmentId:'dept_1'}],
    ['track_1','track','spec_1',{}],['program_1','program','track_1',{}],
    ['course_1','course','program_1',{title:'دورة المهارات',lastEditorUid:'teacher_1',
      outline:[{id:'unit_1',title:'مقدمة'},{id:'unit_2',title:'تطبيق'}]}],
  ])db.put(`${root}/academy_catalog/${id}`,{...common,recordId:id,type,parentId,...extra});
  for(let i=0;i<lessons;i++)db.put(`${root}/academy_catalog/lesson_${String(i).padStart(3,'0')}`,{
    ...common,recordId:`lesson_${String(i).padStart(3,'0')}`,type:'lesson',parentId:'course_1',
    title:`الدرس ${i}`,description:'شرح مفاهيم الوحدة',unitId:'unit_1',sequence:i+1,
    durationSeconds:40+i,prerequisites:[],contentBlocks:[{kind:'text',title:'المحتوى',body:'شرح'}],
    lastEditorUid:'teacher_1',lastReviewerUid:'admin_1'});
  db.put(`${root}/academy_department_access/${D.accessKey('dept_1','admin_1')}`,
    {departmentId:'dept_1',userUid:'admin_1',active:true,rights:['view','approve']});
  return db;
}
const input=(extra={})=>({institutionId:I,courseId:'course_1',...extra});
const call=(db,action,who=teacher,extra={})=>T[action]({db,input:input(extra),auth:who,
  serverTimestamp:()=>'<now>'});
const lesson=(db,id='lesson_000')=>db.at(`${root}/academy_catalog/${id}`);
test('staff list returns audited course scope and bounded summary, never exposes full content',async()=>{
  const db=fixture();const result=await call(db,'list');
  assert.equal(result.items.length,3);assert.equal(result.pageMetrics.loadedLessons,3);
  assert.equal(result.pageMetrics.published,3);assert.equal(result.pageMetrics.plannedSeconds,123);
  assert.equal('contentBlocks' in result.items[0],false);
  assert.equal(result.hasMore,false);assert.equal(result.units.length,2);
  assert.equal(result.scope,'staff_lesson_catalog_page_not_all_course_lessons');
});
test('pagination covers 67 lessons without skipping or repeating IDs and page metrics are not totals',async()=>{
  const db=fixture(67);let cursor=null,ids=[],pages=0;
  do{const p=await call(db,'list',teacher,cursor?{cursor}:{});
    ids.push(...p.items.map(v=>v.id));cursor=p.nextCursor;pages++;
  }while(cursor);
  assert.equal(ids.length,67);assert.equal(new Set(ids).size,67);assert.equal(pages,3);
});
test('student, unrelated teacher and ungranted admin are denied staff controls',async()=>{
  const db=fixture();for(const who of [student,otherTeacher,unauthorized])
    await assert.rejects(call(db,'list',who),/permission_denied|department_permission_denied/);
  assert.equal((await call(db,'list',admin)).items.length,3);
});
test('a revoked admin right is checked live for each request',async()=>{
  const db=fixture();await call(db,'list',admin);
  db.at(`${root}/academy_department_access/${D.accessKey('dept_1','admin_1')}`).active=false;
  await assert.rejects(call(db,'list',admin),/department_permission_denied/);
});
test('detail includes structured blocks and prerequisites only for authorized staff',async()=>{
  const db=fixture();const r=await call(db,'detail',teacher,{lessonId:'lesson_000'});
  assert.equal(r.lesson.contentBlocks[0].kind,'text');assert.equal(r.lesson.revision,4);
  await assert.rejects(call(db,'detail',student,{lessonId:'lesson_000'}),/permission_denied/);
});
test('preflight reports sequence conflict and invalid dependencies without mutating the course',async()=>{
  const db=fixture();const original=structuredClone(lesson(db));
  const data={...original,recordId:'new_lesson',expectedRevision:0,sequence:1};
  const collision=await call(db,'preview',teacher,{lesson:data});
  assert.equal(collision.valid,false);assert.ok(collision.issues.includes('duplicate_lesson_sequence'));
  data.sequence=4;data.prerequisites=['lesson_001'];
  const allowed=await call(db,'preview',teacher,{lesson:data});assert.equal(allowed.valid,true);
  data.prerequisites=['lesson_002'];data.sequence=2;
  const invalid=await call(db,'preview',teacher,{lesson:data});
  assert.ok(invalid.issues.includes('invalid_lesson_prerequisite'));
  assert.deepEqual(lesson(db),original);
});
test('invalid URL, incomplete lesson and optimistic revisions are never treated as ready',async()=>{
  const db=fixture();const draft={...lesson(db),expectedRevision:4,
    contentBlocks:[{kind:'link',title:'مصدر',url:'http://localhost/secrets'}]};
  const invalid=await call(db,'preview',teacher,{lesson:draft});
  assert.ok(!invalid.valid);assert.ok(invalid.issues.includes('invalid_lesson_content'));
  await assert.rejects(call(db,'preview',teacher,{lesson:{...draft,expectedRevision:3}}),
    /revision_conflict/);
});
test('cloning retains safe learning text, creates UNPUBLISHED draft without sequence or dependencies',async()=>{
  const db=fixture(),out=await call(db,'clone',teacher,{lessonId:'lesson_000',newLessonId:'copied_lesson',expectedSourceRevision:4});
  assert.equal(out.id,'copied_lesson');assert.equal(out.status,'draft');
  const cloned=lesson(db,'copied_lesson');assert.equal(cloned.sequence,0);
  assert.equal(cloned.contentBlocks[0].body,'شرح');assert.deepEqual(cloned.prerequisites,[]);
  assert.equal(cloned.lastEditorUid,teacher.uid);assert.equal(cloned.status,'draft');
  assert.equal(lesson(db).status,'published');
});
test('clone cannot overwrite same or existing ID and cannot bypass ownership',async()=>{
  const db=fixture();await assert.rejects(call(db,'clone',teacher,
    {lessonId:'lesson_000',newLessonId:'lesson_000',expectedSourceRevision:4}),/clone_id_must_differ/);
  await assert.rejects(call(db,'clone',teacher,
    {lessonId:'lesson_000',newLessonId:'lesson_001',expectedSourceRevision:4}),/clone_target_exists/);
  await assert.rejects(call(db,'clone',otherTeacher,
    {lessonId:'lesson_000',newLessonId:'new_lesson',expectedSourceRevision:4}),/permission_denied/);
});
test('page CSV neutralizes spreadsheet formula strings and does not include student data',async()=>{
  const db=fixture();lesson(db).title='=HYPERLINK("https://example.org")';
  const result=await call(db,'list',admin,{format:'csv'});
  assert.match(result.csv,/"'=HYPERLINK/);assert.equal(result.csv.split('\r\n').length,4);
  assert.ok(!result.csv.includes('studentUid'));
});
test('history returns event metadata without advertising restorability of old lesson body',async()=>{
  const db=fixture();for(let i=0;i<37;i++)db.put(`${root}/academy_audit/event_${String(i).padStart(3,'0')}`,{
    recordId:'lesson_000',institutionId:I,actorUid:'teacher_1',action:'edit',
    previousRevision:i,newRevision:i+1,digest:crypto.createHash('sha256').update(String(i)).digest('hex')});
  const a=await call(db,'history',admin,{lessonId:'lesson_000'});
  assert.equal(a.items.length,30);assert.equal(a.hasMore,true);
  const b=await call(db,'history',admin,{lessonId:'lesson_000',cursor:a.nextCursor});
  assert.equal(b.items.length,7);assert.equal(b.hasMore,false);
  assert.match(b.scope,/not_restorable/);
});
test('tampered audit metadata or malformed catalogue lesson stops the protected response',async()=>{
  const db=fixture();db.put(`${root}/academy_audit/event_1`,{
    recordId:'lesson_000',institutionId:I,action:'edit',actorUid:'teacher_1',
    newRevision:2,digest:'wrong'});
  await assert.rejects(call(db,'history',admin,{lessonId:'lesson_000'}),/lesson_audit_integrity_failed/);
  lesson(db).revision='fake';
  await assert.rejects(call(db,'detail',admin,{lessonId:'lesson_000'}),/lesson_record_integrity_failed/);
});
test('impact preview separates dependent lessons, tests and assignments, without authorizing delete',async()=>{
  const db=fixture();lesson(db,'lesson_001').prerequisites=['lesson_000'];
  db.put(`${root}/academy_training_assignments/homework_1`,{institutionId:I,lessonId:'lesson_000'});
  db.put(`${root}/academy_practice_quizzes/quiz_1`,{institutionId:I,lessonId:'lesson_000'});
  const impact=await call(db,'impact',admin,{lessonId:'lesson_000'});
  assert.equal(impact.linkedRecords.dependentLessons,1);
  assert.equal(impact.linkedRecords.assignments,1);assert.equal(impact.linkedRecords.quizzes,1);
  assert.equal(impact.complete,true);assert.match(impact.scope,/not_a_safe_deletion/);
});
test('limiting impact sources labels partial results instead of claiming zero dependencies',async()=>{
  const db=fixture();for(let i=0;i<105;i++)db.put(`${root}/academy_practice_quizzes/q_${i}`,{
    institutionId:I,lessonId:'lesson_000'});
  const impact=await call(db,'impact',admin,{lessonId:'lesson_000'});
  assert.equal(impact.complete,false);assert.equal(impact.linkedRecords.quizzes,100);
});
test('studio saves a new lesson draft using existing atomic catalog governance and its audit',async()=>{
  const db=fixture(1);
  const payload={recordId:'lesson_new',title:'التطبيق العملي',description:'تطبيق مفاهيم البرمجة',
    unitId:'unit_2',sequence:1,durationSeconds:600,expectedRevision:0,
    prerequisites:[],contentBlocks:[{kind:'text',title:'شرح',body:'إجابة التمرين'}]};
  const result=await call(db,'save',teacher,{lesson:payload});
  assert.equal(result.status,'draft');assert.equal(result.revision,1);
  const record=lesson(db,'lesson_new');assert.equal(record.status,'draft');
  assert.equal(record.lastEditorUid,'teacher_1');
  assert.equal(record.type,'lesson');
  assert.ok([...db.docs.keys()].some(p=>p.includes('/academy_audit/')));
});
test('submitting and approving via studio reuses institutional independent reviewer and content validation',async()=>{
  const db=fixture(1);
  const payload={recordId:'lesson_new',title:'التطبيق العملي',description:'تطبيق مفاهيم البرمجة',
    unitId:'unit_2',sequence:1,durationSeconds:600,expectedRevision:0,
    prerequisites:[],contentBlocks:[{kind:'text',title:'شرح',body:'إجابة التمرين'}]};
  await call(db,'save',teacher,{lesson:payload});
  await call(db,'decide',teacher,{lessonId:'lesson_new',decision:'submit',expectedRevision:1});
  await assert.rejects(call(db,'decide',teacher,
    {lessonId:'lesson_new',decision:'approve',expectedRevision:2}),/permission_denied/);
  await call(db,'decide',admin,{lessonId:'lesson_new',decision:'approve',expectedRevision:2});
  assert.equal(lesson(db,'lesson_new').status,'published');
  assert.equal(lesson(db,'lesson_new').revision,3);
});
test('studio rejects stale save, unauthorized approver and attempts to edit another course',async()=>{
  const db=fixture(1);
  const payload={recordId:'lesson_000',title:'عنوان معدل',description:'نص',
    unitId:'unit_1',sequence:1,durationSeconds:44,expectedRevision:2,
    prerequisites:[],contentBlocks:[{kind:'text',title:'شرح',body:'محتوى'}]};
  await assert.rejects(call(db,'save',teacher,{lesson:payload}),/revision_conflict/);
  await assert.rejects(call(db,'save',otherTeacher,{lesson:{...payload,expectedRevision:4}}),/permission_denied/);
  await assert.rejects(call(db,'save',admin,{lesson:{...payload,parentId:'course_2'}}),
    /completion_parent_migration_required/);
  await assert.rejects(call(db,'decide',unauthorized,
    {lessonId:'lesson_000',decision:'submit',expectedRevision:4}),/department_permission_denied/);
});
test('full course portfolio aggregates all units, versions and content without student marks',async()=>{
  const db=fixture(37);const result=await call(db,'portfolio',admin,{format:'csv'});
  assert.equal(result.complete,true);assert.equal(result.summary.loadedLessons,37);
  assert.equal(result.byUnit.find(x=>x.unitId==='unit_1').published,37);
  assert.equal(result.csv.split('\r\n').length,38);
  assert.match(result.scope,/not_student_results/);
});
test('portfolio rejects oversized catalog instead of labeling a truncated report complete',async()=>{
  const db=fixture(301);
  await assert.rejects(call(db,'portfolio',admin),/lesson_portfolio_limit_reached/);
});
test('qualityPage reports missing prerequisites and incomplete drafts with paging',async()=>{
  const db=fixture(32);
  lesson(db,'lesson_000').status='draft';lesson(db,'lesson_000').sequence=0;
  lesson(db,'lesson_001').prerequisites=['lesson_000'];
  let result=await call(db,'qualityPage');
  assert.equal(result.items.length,25);
  assert.equal(result.hasMore,true);
  assert.equal(result.needsAttention,2);
  assert.ok(result.items.find(x=>x.lessonId==='lesson_001').issues.includes('invalid_lesson_prerequisite'));
  result=await call(db,'qualityPage',admin,{cursor:result.nextCursor});
  assert.equal(result.items.length,7);
});

test('cloning rejects a stale source revision instead of silently copying a changed lesson',async()=>{
  const db=fixture(1);
  await assert.rejects(call(db,'clone',teacher,{lessonId:'lesson_000',
    newLessonId:'new_lesson',expectedSourceRevision:3}),/revision_conflict/);
  assert.equal(lesson(db,'new_lesson'),undefined);
});
test('atomic lesson clone rollback leaves no copy, sequence key or audit after transaction abort',async()=>{
  const db=fixture(1),size=db.docs.size;db.abort=true;
  await assert.rejects(call(db,'clone',teacher,{lessonId:'lesson_000',
    newLessonId:'new_lesson',expectedSourceRevision:4}),/aborted/);
  assert.equal(db.docs.size,size);
  assert.equal(lesson(db,'new_lesson'),undefined);
});
const Versions=require('../functions/academy_lesson_versions.cjs');
const Scanner=require('../functions/academy_lesson_portfolio_scan.cjs');
const scan=(db,operation,who=teacher,more={})=>Scanner.action({db,
  input:input({operation,...more}),auth:who,serverTimestamp:()=>'<now>'});
test('V6.41.4 previous content is preserved as immutable version on governed save',async()=>{
  const db=fixture(1),old=structuredClone(lesson(db));
  const saved=await call(db,'save',teacher,{lesson:{...old,status:'draft',title:'عنوان مُحدَّث',expectedRevision:4}});
  assert.equal(saved.revision,5);assert.equal(lesson(db).status,'draft');
  const versions=await call(db,'versions',teacher,{lessonId:'lesson_000'});
  assert.equal(versions.items.find(x=>x.revision===4).available,true);
  assert.equal(versions.items.find(x=>x.revision===5).available,true);
  assert.equal(versions.items.find(x=>x.revision===3).available,false);
  const before=await call(db,'versionDetail',teacher,{lessonId:'lesson_000',versionRevision:4});
  assert.equal(before.version.title,old.title);
  assert.ok(before.changedFields.includes('title'));
  assert.equal(before.currentRevision,5);
});
test('V6.41.4 original workflow captures all submit/approve revisions and refuses tampered history',async()=>{
  const db=fixture(1),old=structuredClone(lesson(db));
  await call(db,'save',teacher,{lesson:{...old,status:'draft',title:'محتوى موثق',expectedRevision:4}});
  await call(db,'decide',teacher,{lessonId:'lesson_000',decision:'submit',expectedRevision:5});
  await call(db,'decide',admin,{lessonId:'lesson_000',decision:'approve',expectedRevision:6});
  assert.equal(lesson(db).revision,7);
  const all=await call(db,'versions',admin,{lessonId:'lesson_000'});
  assert.deepEqual(all.items.filter(x=>x.available).map(x=>x.revision),[7,6,5,4]);
  const id=Versions.key('lesson_000',5);
  db.at(`${root}/academy_lesson_versions/${id}`).body.title='بيانات تم العبث بها';
  await assert.rejects(call(db,'versionDetail',admin,
    {lessonId:'lesson_000',versionRevision:5}),/lesson_version_integrity_failed/);
});
test('V6.41.4 restoration creates a NEW draft with original catalog audit, never republishing silently',async()=>{
  const db=fixture(1),old=structuredClone(lesson(db));
  await call(db,'save',teacher,{lesson:{...old,status:'draft',title:'عنوان للتعديل',expectedRevision:4}});
  const result=await call(db,'restoreVersion',teacher,{lessonId:'lesson_000',
    versionRevision:4,expectedRevision:5,reason:'استرجاع النسخة السابقة بعد المراجعة'});
  assert.equal(result.revision,6);assert.equal(result.status,'draft');
  assert.equal(result.sourceRevision,4);assert.equal(lesson(db).title,old.title);
  assert.equal(lesson(db).status,'draft');
  assert.ok([...db.docs.keys()].some(p=>p.includes('/academy_lesson_restore_audit/')));
  assert.equal((await call(db,'versions',teacher,{lessonId:'lesson_000'})).items[0].revision,6);
});
test('V6.41.4 old or unavailable revisions cannot be restored, and restores require live authorization',async()=>{
  const db=fixture(1),old=structuredClone(lesson(db));
  await call(db,'save',teacher,{lesson:{...old,status:'draft',title:'نص آخر',expectedRevision:4}});
  for(const person of [student,otherTeacher,unauthorized])
    await assert.rejects(call(db,'restoreVersion',person,{lessonId:'lesson_000',
      versionRevision:4,expectedRevision:5,reason:'سبب موثق للإعادة'}),
      /permission_denied|department_permission_denied/);
  await assert.rejects(call(db,'restoreVersion',teacher,{lessonId:'lesson_000',
    versionRevision:3,expectedRevision:5,reason:'استرجاع نسخة قديمة'}),/lesson_historical_snapshot_unavailable/);
  await assert.rejects(call(db,'restoreVersion',teacher,{lessonId:'lesson_000',
    versionRevision:4,expectedRevision:4,reason:'استرجاع نسخة قديمة'}),/revision_conflict/);
  const saved=structuredClone(lesson(db));db.abort=true;
  await assert.rejects(call(db,'restoreVersion',teacher,{lessonId:'lesson_000',
    versionRevision:4,expectedRevision:5,reason:'استرجاع نسخة قديمة'}),/aborted/);
  assert.deepEqual(lesson(db),saved);
});
test('V6.41.4 scan covers 427 mixed course catalog records with no fabricated partial totals',async()=>{
  const db=fixture(425);
  db.at(`${root}/academy_catalog/course_1`).outline=Array.from({length:5},(_,i)=>({
    id:`unit_${i+1}`,title:`الوحدة ${i+1}`}));
  for(let i=0;i<425;i++){const row=lesson(db,`lesson_${String(i).padStart(3,'0')}`);
    row.unitId=`unit_${Math.floor(i/100)+1}`;row.sequence=i%100+1;}
  db.put(`${root}/academy_catalog/other_1`,{recordId:'other_1',institutionId:I,
    type:'attachment',parentId:'course_1'});
  let r=await scan(db,'start',admin,{expectedRevision:0});let steps=0;
  assert.equal(r.scan.summary,null);
  do{
    r=await scan(db,'advance',admin,{expectedRevision:r.scan.revision});steps++;
    if(!r.scan.complete)assert.equal(r.scan.summary,null);
  }while(!r.scan.complete&&steps<30);
  assert.equal(r.scan.complete,true);assert.equal(r.scan.summary.loadedLessons,425);
  assert.equal(r.scan.inspectedRecords,426);
  assert.equal(r.scan.summary.published,425);assert.ok(steps>12);
  assert.equal((await scan(db,'status',admin)).scan.summary.loadedLessons,425);
  const ids=[];let cursor=null,exportPages=0,lines=0;
  do{
    const page=await scan(db,'exportPage',admin,cursor?{cursor}:{});
    lines+=page.rows;
    if(page.nextCursor)ids.push(page.nextCursor);
    cursor=page.nextCursor;exportPages++;
  }while(cursor&&exportPages<30);
  assert.equal(lines,425);assert.equal(exportPages,18);
});
test('V6.41.4 incomplete scan forbids comprehensive export and changed catalog epoch invalidates it',async()=>{
  const db=fixture(41);let s=await scan(db,'start',teacher,{expectedRevision:0});
  await assert.rejects(scan(db,'exportPage',teacher),/lesson_scan_not_complete/);
  s=await scan(db,'advance',teacher,{expectedRevision:s.scan.revision});
  const E=require('../functions/academy_completion_batch_logic.cjs');
  const ref=E.epochRef(db.doc(root),'course_1',null);
  db.put(ref.path,{schemaVersion:1,institutionId:I,courseId:'course_1',recordId:'course_1',revision:1});
  await assert.rejects(scan(db,'advance',teacher,{expectedRevision:s.scan.revision}),
    /lesson_scan_stale_restart_required/);
});
test('V6.41.4 audited scan declines tampered receipt, spoofed owner and unauthorized users',async()=>{
  const db=fixture(10);const s=await scan(db,'start',teacher,{expectedRevision:0});
  const id=Scanner.id(I,'course_1',teacher.uid);
  db.at(`${root}/academy_lesson_portfolio_scan_audit/${id}_r1`).digest='changed';
  await assert.rejects(scan(db,'status',teacher),/lesson_scan_receipt_invalid/);
  await assert.rejects(scan(db,'status',student),/permission_denied/);
  assert.equal(s.scan.complete,false);
});
const Gate=require('../functions/academy_lesson_access_transaction.cjs');
const GLogic=require('../functions/academy_lesson_access_logic.cjs');
const gcall=(db,action,who=teacher,extra={})=>Gate.run({db,
  input:input({action,lessonId:'lesson_000',...extra}),auth:who,
  serverTimestamp:()=>'<now>'});
test('V6.41.4 lesson gate proposal requires independent admin decision and live department grant',async()=>{
  const db=fixture(1);
  const p=await gcall(db,'gatePropose',teacher,{mode:'hidden',startOn:'',endOn:'',
    expectedCourseRevision:4,expectedLessonRevision:4,expectedGateRevision:0,
    reason:'إخفاء الدرس حتى اكتمال تحديث مراجعته'});
  assert.equal(lesson(db).lessonVisibility,undefined);
  await assert.rejects(gcall(db,'gateDecide',teacher,{requestId:p.requestId,
    decision:'approve',expectedRevision:1}),/permission_denied/);
  await assert.rejects(gcall(db,'gateDecide',unauthorized,{requestId:p.requestId,
    decision:'approve',expectedRevision:1}),/department_permission_denied/);
  const approved=await gcall(db,'gateDecide',admin,{requestId:p.requestId,
    decision:'approve',expectedRevision:1});
  assert.equal(approved.status,'approved');assert.equal(approved.gateRevision,1);
  assert.equal(lesson(db).lessonVisibility.mode,'hidden');
  assert.equal(GLogic.isAvailable(lesson(db),db.at(`${root}/academy_catalog/course_1`)),false);
  assert.equal((await gcall(db,'gateList',teacher)).gateRevision,1);
  assert.equal(lesson(db).revision,4); // access update doesn't forge curricular approval
  assert.ok([...db.docs.keys()].some(key=>key.includes('/academy_course_catalog_epochs/')));
});
test('V6.41.4 UTC lesson schedule obeys exact inclusive and exclusive boundaries and unit policy',async()=>{
  const db=fixture(1);
  const p=await gcall(db,'gatePropose',teacher,{mode:'scheduled',startOn:'2026-11-25',
    endOn:'2026-11-27',expectedCourseRevision:4,expectedLessonRevision:4,
    expectedGateRevision:0,reason:'افتتاح الدرس خلال نافذة زمنية محددة'});
  await gcall(db,'gateDecide',admin,{requestId:p.requestId,decision:'approve',expectedRevision:1});
  const course=db.at(`${root}/academy_catalog/course_1`);
  assert.equal(GLogic.isAvailable(lesson(db),course,new Date('2026-11-24T23:59:59.999Z')),false);
  assert.equal(GLogic.isAvailable(lesson(db),course,new Date('2026-11-25T00:00:00Z')),true);
  assert.equal(GLogic.isAvailable(lesson(db),course,new Date('2026-11-27T00:00:00Z')),false);
  course.unitAccess={unit_1:{mode:'hidden'}};
  assert.equal(GLogic.isAvailable(lesson(db),course,new Date('2026-11-25T12:00:00Z')),false);
});
test('V6.41.4 lesson gate rejects stale revisions, invalid dates, tampered requests and self-approval',async()=>{
  const db=fixture(1);
  await assert.rejects(gcall(db,'gatePropose',teacher,{mode:'scheduled',
    startOn:'2026-02-29',endOn:'2026-03-03',expectedCourseRevision:4,
    expectedLessonRevision:4,expectedGateRevision:0,reason:'فترة إتاحة غير صالحة'}),
    /invalid_unit_date/);
  const p=await gcall(db,'gatePropose',admin,{mode:'hidden',startOn:'',endOn:'',
    expectedCourseRevision:4,expectedLessonRevision:4,expectedGateRevision:0,
    reason:'تعليق النشر حتى مراجعة الجودة'});
  await assert.rejects(gcall(db,'gateDecide',admin,{requestId:p.requestId,
    decision:'approve',expectedRevision:1}),/separation_of_duties/);
  const request=db.at(`${root}/academy_lesson_gate_requests/${p.requestId}`);
  request.mode='open';
  await assert.rejects(gcall(db,'gateDecide',admin,{requestId:p.requestId,
    decision:'reject',decisionReason:'ضرورة مراجعة المحتوى أولًا',expectedRevision:1}),
    /separation_of_duties|lesson_gate_request_integrity_failed/);
  assert.equal(lesson(db).lessonVisibility,undefined);
});
test('V6.41.4 student directory rejects hidden lesson and shows only valid published data',async()=>{
  const db=fixture(1),row=lesson(db);
  row.lessonVisibility={mode:'hidden'};
  assert.equal(GLogic.isAvailable(row,db.at(`${root}/academy_catalog/course_1`)),false);
  assert.throws(()=>GLogic.assertAvailable(row,db.at(`${root}/academy_catalog/course_1`)),
    /lesson_not_available/);
  row.lessonVisibility={mode:'open'};
  assert.equal(GLogic.isAvailable(row,db.at(`${root}/academy_catalog/course_1`)),true);
});
test('V6.41.4 ordinary curriculum save preserves independent lesson gate',async()=>{
  const db=fixture(1),current=lesson(db);
  const proposal=await gcall(db,'gatePropose',teacher,{mode:'hidden',startOn:'',endOn:'',
    expectedCourseRevision:4,expectedLessonRevision:4,expectedGateRevision:0,
    reason:'إغلاق الدرس قبل تحديث شرح المحتوى'});
  await gcall(db,'gateDecide',admin,{requestId:proposal.requestId,
    decision:'approve',expectedRevision:1});
  await call(db,'save',teacher,{lesson:{...current,title:'محتوى أحدث',status:'draft',expectedRevision:4}});
  assert.equal(lesson(db).lessonVisibility.mode,'hidden');
  assert.equal(lesson(db).lessonVisibilityRevision,1);
});
const Bulk=require('../functions/academy_lesson_bulk_import.cjs');
const bulk=(db,operation,who=teacher,more={})=>Bulk.run({db,
  input:input({operation,batchId:'batch_1',...more}),auth:who,
  serverTimestamp:()=>'<now>'});
const importLesson=(id,n)=>({recordId:id,title:`الدرس المستورد ${n}`,
  description:'محتوى قابل للتدقيق والمراجعة',unitId:'unit_1',sequence:n,
  durationSeconds:170,prerequisites:[],contentBlocks:[{kind:'text',
    title:'شرح المفهوم',body:'محتوى معتمد بعد المراجعة فقط'}]});
test('V6.41.4 JSON course import creates independent reviewable drafts with atomic checkpoints',async()=>{
  const db=fixture(1);
  const started=await bulk(db,'start',teacher,{expectedCourseRevision:4,
    lessons:[importLesson('import_1',2),importLesson('import_2',3)]});
  assert.equal(started.batch.status,'running');assert.equal(started.batch.processed,0);
  assert.equal(lesson(db,'import_1'),undefined);
  const first=await bulk(db,'advance',teacher,{expectedRevision:started.batch.revision});
  assert.equal(first.batch.processed,1);assert.equal(first.createdLessonId,'import_1');
  assert.equal(lesson(db,'import_1').status,'draft');
  const second=await bulk(db,'advance',teacher,{expectedRevision:first.batch.revision});
  assert.equal(second.batch.status,'completed');assert.equal(second.batch.processed,2);
  assert.equal(lesson(db,'import_2').status,'draft');
  await assert.rejects(bulk(db,'advance',teacher,{expectedRevision:first.batch.revision}),
    /revision_conflict/);
});
test('V6.41.4 imported lesson collision rolls back checkpoint and remains resumable',async()=>{
  const db=fixture(1);const result=await bulk(db,'start',teacher,{
    expectedCourseRevision:4,lessons:[importLesson('import_1',1)]});
  await assert.rejects(bulk(db,'advance',teacher,
    {expectedRevision:result.batch.revision}),/duplicate_lesson_sequence/);
  assert.equal((await bulk(db,'status',teacher)).batch.processed,0);
  assert.equal(lesson(db,'import_1'),undefined);
});
test('V6.41.4 batch import forbids duplicate source IDs/sequences and invalid data',async()=>{
  const db=fixture(1);for(const plans of [
    [importLesson('import_1',2),importLesson('import_1',3)],
    [importLesson('import_1',2),importLesson('import_2',2)],
    [importLesson('import_1',2),importLesson('import_2',101)],
  ])await assert.rejects(bulk(db,'start',teacher,
    {expectedCourseRevision:4,lessons:plans}),/lesson_import_|invalid_lesson_profile/);
  assert.equal((await bulk(db,'start',teacher,{expectedCourseRevision:4,
    lessons:[importLesson('import_3',3)]})).batch.processed,0);
});
test('V6.41.4 bulk import rejects forged checkpoint, unauthorized account and duplicate batch key',async()=>{
  const db=fixture(1);const created=await bulk(db,'start',teacher,
    {expectedCourseRevision:4,lessons:[importLesson('import_3',3)]});
  await assert.rejects(bulk(db,'start',teacher,{expectedCourseRevision:4,
    lessons:[importLesson('import_4',4)]}),/lesson_import_batch_exists/);
  await assert.rejects(bulk(db,'status',otherTeacher),/permission_denied/);
  const id=Bulk.key(I,'course_1',teacher.uid,'batch_1');
  db.at(`${root}/academy_lesson_import_receipts/${id}_r1`).digest='not_really_a_digest';
  await assert.rejects(bulk(db,'advance',teacher,
    {expectedRevision:created.batch.revision}),/lesson_import_receipt_invalid/);
});
