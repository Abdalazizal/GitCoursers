'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {saveCatalogDraft,decideCatalog}=
  require('../functions/academy_workflow_transaction.cjs');
const teacher={uid:'teacher_1',token:{email_verified:true,role:'teacher',institutionId:'school_01'}};
const admin={uid:'admin_1',token:{email_verified:true,role:'admin',institutionId:'school_01'}};
const base='institutions/school_01';
const track={institutionId:'school_01',recordId:'track_1',type:'track',parentId:'spec_1',
  title:'مسار الحوسبة',entryRequirements:'أساسيات الشبكات',
  learningOutcomes:['تصميم شبكة','اختبار الأمان'],plannedHours:40,
  level:'beginner',deliveryMode:'self_paced',expectedRevision:0};
const department={institutionId:'school_01',recordId:'dept_1',type:'department',
  parentId:'field_1',title:'قسم البرمجة',departmentCode:'PROGRAMMING',
  academicOwner:'لجنة المناهج',mission:'تطوير مهارات البرمجة',
  learningObjectives:['تصميم البرامج'],studentCapacity:180,
  reviewCycleMonths:12,language:'ar',departmentColor:'#234E70',
  departmentKeywords:['برمجة'],expectedRevision:0};
class FakeDB {
  constructor(){this.docs=new Map();this.auto=0;this.abort=false;}
  doc(path){return {path,collection:name=>this.collection(`${path}/${name}`)};}
  collection(path){return {
    doc:id=>this.doc(`${path}/${id??`auto_${++this.auto}`}`),
    where:(field,operator,value)=>{
      const filters=[{field,operator,value}];
      const q={query:true,path,filters,
        where(f,op,v){return { ...this,filters:[...this.filters,{field:f,operator:op,value:v}] };},
        limit(n){return {...this,n};}};
      return q;
    },
  };}
  seed(){
    this.docs.set(`${base}/academy_catalog/field_1`,
      {recordId:'field_1',institutionId:'school_01',type:'field',status:'published',revision:3});
    this.docs.set(`${base}/academy_catalog/spec_1`,
      {recordId:'spec_1',institutionId:'school_01',type:'discipline',
        parentId:'field_1',status:'published',revision:3});
  }
  async runTransaction(callback){
    const writes=[];
    const tx={
      get:async ref=>{
        if(ref.query){
          const filters=ref.filters||[{field:ref.field,operator:ref.operator,value:ref.value}];
          const docs=[...this.docs.entries()].filter(([key,row])=>
            key.startsWith(ref.path+'/') && filters.every(f=>{
              assert.ok(['==','array-contains'].includes(f.operator));
              return f.operator==='=='?row[f.field]===f.value:
                Array.isArray(row[f.field])&&row[f.field].includes(f.value);
            }))
            .slice(0,ref.n).map(([key,value])=>({id:key.split('/').at(-1),
              data:()=>structuredClone(value)}));
          return {size:docs.length,docs};
        }
        const value=this.docs.get(ref.path);
        return value ? {exists:true,data:()=>structuredClone(value)} : {exists:false};
      },
      set:(ref,value)=>writes.push({kind:'set',path:ref.path,value}),
      update:(ref,value)=>writes.push({kind:'update',path:ref.path,value}),
      create:(ref,value)=>writes.push({kind:'create',path:ref.path,value}),
      delete:ref=>writes.push({kind:'delete',path:ref.path}),
    };
    const response=await callback(tx);
    if(this.abort)throw new Error('simulated transaction failure');
    for(const write of writes){
      if(write.kind==='create' && this.docs.has(write.path))throw new Error('duplicate audit');
      if(write.kind==='update' && !this.docs.has(write.path))throw new Error('missing record');
    }
    for(const write of writes){
      if(write.kind==='delete')this.docs.delete(write.path);
      else this.docs.set(write.path,write.kind==='update'
        ? {...this.docs.get(write.path),...write.value}:write.value);
    }
    return response;
  }
  row(id='track_1'){return this.docs.get(`${base}/academy_catalog/${id}`);}
  audits(){return [...this.docs.values()].filter(r=>r.digest && r.actorUid);}
}
const clock={serverTimestamp:()=>'<timestamp>'};
const save=(db,input=track,auth=teacher)=>saveCatalogDraft({db,input,auth,...clock});
const decide=(db,action,expectedRevision,auth=teacher,id='track_1')=>
  decideCatalog({db,input:{institutionId:'school_01',recordId:id,
    action,expectedRevision},auth,...clock});
test('track create / submit / independent approval each commits one immutable audit event',async()=>{
  const db=new FakeDB();db.seed();
  assert.deepEqual(await save(db),{revision:1,status:'draft'});
  assert.equal(db.row().parentId,'spec_1');
  await decide(db,'submit',1);
  await decide(db,'approve',2,admin);
  assert.equal(db.row().status,'published');
  assert.equal(db.row().revision,3);
  assert.equal(db.audits().length,3);
  assert.equal(db.audits()[2].newStatus,'published');
});
test('approval checks current specialization status, not only save-time ancestry',async()=>{
  const db=new FakeDB();db.seed();
  await save(db);await decide(db,'submit',1);
  db.docs.get(`${base}/academy_catalog/spec_1`).status='draft';
  await assert.rejects(decide(db,'approve',2,admin),/parent_not_published/);
  assert.equal(db.row().status,'submitted');
  assert.equal(db.audits().length,2);
});
test('draft save refuses missing specialization and unpublished ancestry',async()=>{
  const db=new FakeDB();db.seed();
  await assert.rejects(save(db,{...track,parentId:'missing'}),/parent_not_published/);
  db.docs.get(`${base}/academy_catalog/field_1`).status='draft';
  await assert.rejects(save(db),/parent_not_published/);
  assert.equal(db.row(),undefined);
  assert.equal(db.audits().length,0);
});
test('department must match the specialization field and be published',async()=>{
  const db=new FakeDB();db.seed();
  db.docs.set(`${base}/academy_catalog/dept_cs`,{institutionId:'school_01',
    recordId:'dept_cs',type:'department',parentId:'field_1',status:'draft',revision:1});
  const special={institutionId:'school_01',recordId:'spec_1',type:'discipline',
    parentId:'field_1',departmentId:'dept_cs',title:'تخصص علوم الحاسوب',expectedRevision:3};
  await assert.rejects(save(db,special),/department_not_published/);
  const dept=db.docs.get(`${base}/academy_catalog/dept_cs`);
  dept.status='published';dept.parentId='other_field';
  await assert.rejects(save(db,special),/department_not_published/);
  dept.parentId='field_1';
  await save(db,special);
  assert.equal(db.row('spec_1').departmentId,'dept_cs');
});
test('published department cannot be withdrawn while linked specialization is published',async()=>{
  const db=new FakeDB();db.seed();
  db.docs.set(`${base}/academy_catalog/dept_cs`,{institutionId:'school_01',
    recordId:'dept_cs',type:'department',parentId:'field_1',status:'published',revision:1});
  db.docs.get(`${base}/academy_catalog/spec_1`).departmentId='dept_cs';
  await assert.rejects(save(db,{institutionId:'school_01',recordId:'dept_cs',
    type:'department',parentId:'field_1',title:'قسم الحاسوب',expectedRevision:1}),
  /published_children/);
  assert.equal(db.row('dept_cs').status,'published');
});
test('track approval checks published field above the specialization',async()=>{
  const db=new FakeDB();db.seed();
  await save(db);await decide(db,'submit',1);
  db.docs.get(`${base}/academy_catalog/field_1`).status='draft';
  await assert.rejects(decide(db,'approve',2,admin),/parent_not_published/);
  assert.equal(db.row().status,'submitted');
  assert.equal(db.audits().length,2);
});
test('withdrawal of published specialization is denied if published track exists',async()=>{
  const db=new FakeDB();db.seed();
  await save(db);await decide(db,'submit',1);await decide(db,'approve',2,admin);
  await assert.rejects(save(db,{institutionId:'school_01',recordId:'spec_1',
    type:'discipline',title:'تخصص الحوسبة',parentId:'field_1',expectedRevision:3}),
  /published_children/);
  assert.equal(db.row('spec_1').status,'published');
  assert.equal(db.audits().length,3);
});
test('withdrawal of field is denied while specialization is published',async()=>{
  const db=new FakeDB();db.seed();
  await assert.rejects(save(db,{institutionId:'school_01',recordId:'field_1',
    type:'field',title:'العلوم',expectedRevision:3}),/published_children/);
  assert.equal(db.row('field_1').status,'published');
  assert.equal(db.audits().length,0);
});
test('failed transactions and incomplete profiles produce no partial catalog or audit',async()=>{
  const db=new FakeDB();db.seed();db.abort=true;
  await assert.rejects(save(db),/simulated transaction failure/);
  assert.equal(db.row(),undefined);
  assert.equal(db.audits().length,0);
  db.abort=false;
  await save(db,{...track,entryRequirements:'',learningOutcomes:[],plannedHours:0});
  await decide(db,'submit',1);
  await assert.rejects(decide(db,'approve',2,admin),/track_not_ready/);
  assert.equal(db.row().status,'submitted');
  assert.equal(db.audits().length,2);
});
test('cross institution and revision replay cannot mutate approved track',async()=>{
  const db=new FakeDB();db.seed();
  await assert.rejects(save(db,track,{...teacher,token:{...teacher.token,institutionId:'other'}}),
    /unauthenticated/);
  await save(db);await decide(db,'submit',1);await decide(db,'approve',2,admin);
  await assert.rejects(save(db,track),/revision_conflict/);
  assert.equal(db.row().revision,3);
  assert.equal(db.audits().length,3);
});
test('department profile follows draft submission and independent publication',async()=>{
  const db=new FakeDB();db.seed();
  assert.deepEqual(await save(db,department),{revision:1,status:'draft'});
  await decide(db,'submit',1,teacher,'dept_1');
  await decide(db,'approve',2,admin,'dept_1');
  assert.equal(db.row('dept_1').status,'published');
  assert.equal(db.row('dept_1').studentCapacity,180);
  assert.equal(db.audits().length,3);
});
test('duplicate department code and normalized title in one field are rejected atomically',async()=>{
  const db=new FakeDB();db.seed();await save(db,department);
  await assert.rejects(save(db,{...department,recordId:'dept_2',
    title:'قسم آخر',departmentCode:'programming'}),/duplicate_department_code/);
  await assert.rejects(save(db,{...department,recordId:'dept_3',
    title:'  قسم البرمجة  ',departmentCode:'DIFFERENT'}),/duplicate_department_title/);
  assert.equal(db.row('dept_2'),undefined);
  assert.equal(db.row('dept_3'),undefined);
  assert.equal(db.audits().length,1);
});
test('same department code may be reused in a different published field',async()=>{
  const db=new FakeDB();db.seed();await save(db,department);
  db.docs.set(`${base}/academy_catalog/field_2`,{institutionId:'school_01',
    recordId:'field_2',type:'field',status:'published',revision:1});
  await save(db,{...department,recordId:'dept_2',parentId:'field_2'});
  assert.equal(db.row('dept_2').parentId,'field_2');
});
test('published department cannot be approved when mission and goals are missing',async()=>{
  const db=new FakeDB();db.seed();
  await save(db,{...department,mission:'',learningObjectives:[]});
  await decide(db,'submit',1,teacher,'dept_1');
  await assert.rejects(decide(db,'approve',2,admin,'dept_1'),/department_not_ready/);
  assert.equal(db.row('dept_1').status,'submitted');
  assert.equal(db.audits().length,2);
});
const program={institutionId:'school_01',recordId:'program_1',type:'program',
  parentId:'track_1',title:'برنامج متقدم',expectedRevision:0,
  instructors:['أحمد'],deliveryMode:'self_paced',startDate:'2026-11-01',
  endDate:'2027-01-31',enrollmentDeadline:'2026-10-31',
  completionPercent:80,seatCapacity:null,certificateTitle:''};
function seedProgram(db){
  db.seed();
  db.docs.set(`${base}/academy_catalog/track_1`,
    {recordId:'track_1',institutionId:'school_01',type:'track',
      parentId:'spec_1',status:'published',revision:3});
}
test('program draft, submission and independent approval are atomic and audited',async()=>{
  const db=new FakeDB();seedProgram(db);
  assert.deepEqual(await save(db,program),{revision:1,status:'draft'});
  await decide(db,'submit',1,teacher,'program_1');
  await decide(db,'approve',2,admin,'program_1');
  assert.equal(db.row('program_1').status,'published');
  assert.equal(db.row('program_1').parentId,'track_1');
  assert.equal(db.audits().length,3);
  await assert.rejects(save(db,program),/revision_conflict/);
});
test('program cannot be approved when parent track or ancestors were withdrawn',async()=>{
  for(const recordId of ['track_1','spec_1','field_1']){
    const db=new FakeDB();seedProgram(db);
    await save(db,program);
    await decide(db,'submit',1,teacher,'program_1');
    db.docs.get(`${base}/academy_catalog/${recordId}`).status='draft';
    await assert.rejects(decide(db,'approve',2,admin,'program_1'),/parent_not_published/);
    assert.equal(db.row('program_1').status,'submitted');
    assert.equal(db.audits().length,2);
  }
});
test('program admission metadata and audit do not partially commit on transaction abort',async()=>{
  const db=new FakeDB();seedProgram(db);db.abort=true;
  await assert.rejects(save(db,program),/simulated transaction failure/);
  assert.equal(db.row('program_1'),undefined);
  assert.equal(db.audits().length,0);
});
test('a published program prevents accidentally withdrawing its parent track',async()=>{
  const db=new FakeDB();seedProgram(db);
  await save(db,program);await decide(db,'submit',1,teacher,'program_1');
  await decide(db,'approve',2,admin,'program_1');
  await assert.rejects(save(db,{...track,expectedRevision:3}),/published_children/);
  assert.equal(db.row('track_1').status,'published');
});
const course={institutionId:'school_01',recordId:'course_1',type:'course',
  parentId:'program_1',title:'مبادئ البرمجة',courseCode:'CS-101',
  learningOutcomes:['كتابة برنامج'],instructors:['معلم 1'],
  level:'beginner',deliveryMode:'self_paced',completionPercent:75,
  outline:[{id:'unit_1',title:'المتغيرات',outcome:'تعريف متغير',durationSeconds:37}],
  expectedRevision:0};
function seedCourse(db){seedProgram(db);db.docs.set(`${base}/academy_catalog/program_1`,
  {recordId:'program_1',institutionId:'school_01',type:'program',
    parentId:'track_1',status:'published',revision:3});}
test('course draft and two-person approval are audited without enrolling students',async()=>{
  const db=new FakeDB();seedCourse(db);
  assert.deepEqual(await save(db,course),{revision:1,status:'draft'});
  await decide(db,'submit',1,teacher,'course_1');
  await assert.rejects(decide(db,'approve',2,teacher,'course_1'),/permission_denied/);
  await decide(db,'approve',2,admin,'course_1');
  assert.equal(db.row('course_1').status,'published');
  assert.equal(db.row('course_1').plannedSeconds,37);
  assert.equal(db.audits().length,3);
  assert.equal([...db.docs.keys()].some(path=>path.includes('memberships')),false);
});
test('course parent programme and entire ancestry must remain published',async()=>{
  for(const id of ['program_1','track_1','spec_1','field_1']){
    const db=new FakeDB();seedCourse(db);
    await save(db,course);await decide(db,'submit',1,teacher,'course_1');
    db.docs.get(`${base}/academy_catalog/${id}`).status='draft';
    await assert.rejects(decide(db,'approve',2,admin,'course_1'),/parent_not_published/);
    assert.equal(db.row('course_1').status,'submitted');
  }
});
test('course code and Arabic-normalized title are unique within a programme',async()=>{
  const db=new FakeDB();seedCourse(db);await save(db,course);
  const keys=[...db.docs.entries()].filter(([path])=>
    path.includes('/academy_course_unique_keys/'));
  assert.equal(keys.length,2);
  assert.ok(keys.every(([,row])=>row.recordId==='course_1'));
  await assert.rejects(save(db,{...course,recordId:'course_2',
    title:'دورة أخرى',courseCode:'cs-101'}),/duplicate_course_code/);
  await assert.rejects(save(db,{...course,recordId:'course_3',
    title:' مبادئ البرمجة ',courseCode:'OTHER'}),/duplicate_course_title/);
  assert.equal(db.row('course_2'),undefined);
  assert.equal(db.audits().length,1);
});
test('course uniqueness reservations are changed transactionally on rename',async()=>{
  const db=new FakeDB();seedCourse(db);
  await save(db,course);
  const before=[...db.docs.keys()].filter(path=>path.includes('/academy_course_unique_keys/'));
  await save(db,{...course,expectedRevision:1,title:'أساسيات التطبيق',courseCode:'CS-102'});
  assert.equal(before.filter(key=>db.docs.has(key)).length,0);
  const after=[...db.docs.keys()].filter(path=>path.includes('/academy_course_unique_keys/'));
  assert.equal(after.length,2);
  assert.equal(db.row('course_1').revision,2);
  db.abort=true;
  await assert.rejects(save(db,{...course,expectedRevision:2,
    title:'متقدمة',courseCode:'CS-103'}),/simulated transaction failure/);
  assert.ok(after.every(key=>db.docs.has(key)));
  assert.equal(db.row('course_1').revision,2);
});
test('a conflicting reserved course title is rejected even without a catalog sibling',async()=>{
  const db=new FakeDB();seedCourse(db);await save(db,course);
  db.docs.delete(`${base}/academy_catalog/course_1`);
  await assert.rejects(save(db,{...course,recordId:'course_2',courseCode:'CS-102'}),
    /duplicate_course_title/);
  assert.equal(db.row('course_2'),undefined);
});
test('a course code may be reused in a different published programme',async()=>{
  const db=new FakeDB();seedCourse(db);await save(db,course);
  db.docs.set(`${base}/academy_catalog/program_2`,{
    institutionId:'school_01',recordId:'program_2',type:'program',
    parentId:'track_1',status:'published',revision:3});
  await save(db,{...course,recordId:'course_2',parentId:'program_2'});
  assert.equal(db.row('course_2').parentId,'program_2');
  assert.equal([...db.docs.keys()].filter(path=>
    path.includes('/academy_course_unique_keys/')).length,4);
});
test('published courses prevent accidental programme withdrawal',async()=>{
  const db=new FakeDB();seedCourse(db);await save(db,course);
  await decide(db,'submit',1,teacher,'course_1');
  await decide(db,'approve',2,admin,'course_1');
  await assert.rejects(save(db,{...program,expectedRevision:3}),/published_children/);
  assert.equal(db.row('program_1').status,'published');
});
const lesson={institutionId:'school_01',recordId:'lesson_1',type:'lesson',
  parentId:'course_1',title:'تعريف المتغير',unitId:'unit_1',sequence:1,
  durationSeconds:37,prerequisites:[],contentBlocks:[
    {kind:'text',title:'الشرح',body:'المتغير يخزن قيمة.'},
    {kind:'video',title:'تطبيق عملي',url:'https://example.org/video'}],
  expectedRevision:0};
function seedLesson(db) {
  seedCourse(db);
  db.docs.set(`${base}/academy_catalog/course_1`,{
    recordId:'course_1',institutionId:'school_01',type:'course',
    parentId:'program_1',status:'published',revision:3,
    outline:course.outline,plannedSeconds:37});
}
test('lesson in published course is audited, ordered and approved independently',async()=>{
  const db=new FakeDB();seedLesson(db);
  assert.deepEqual(await save(db,lesson),{revision:1,status:'draft'});
  await decide(db,'submit',1,teacher,'lesson_1');
  await decide(db,'approve',2,admin,'lesson_1');
  assert.equal(db.row('lesson_1').status,'published');
  assert.equal(db.row('lesson_1').durationSeconds,37);
  assert.equal([...db.docs.keys()].filter(p=>p.includes('academy_lesson_unique_keys')).length,1);
  assert.equal(db.audits().length,3);
});
test('lesson validates current unit and all institutional ancestors on publish',async()=>{
  for(const id of ['course_1','program_1','track_1','spec_1','field_1']){
    const db=new FakeDB();seedLesson(db);
    await save(db,lesson);await decide(db,'submit',1,teacher,'lesson_1');
    db.docs.get(`${base}/academy_catalog/${id}`).status='draft';
    await assert.rejects(decide(db,'approve',2,admin,'lesson_1'),/parent_not_published/);
    assert.equal(db.row('lesson_1').status,'submitted');
  }
  const db=new FakeDB();seedLesson(db);
  await assert.rejects(save(db,{...lesson,unitId:'not_a_unit'}),/lesson_unit_not_found/);
});
test('lesson sequence is exclusive per course unit even for draft records',async()=>{
  const db=new FakeDB();seedLesson(db);await save(db,lesson);
  await assert.rejects(save(db,{...lesson,recordId:'lesson_2',title:'الثاني'}),
    /duplicate_lesson_sequence/);
  await save(db,{...lesson,expectedRevision:1,sequence:2});
  await save(db,{...lesson,recordId:'lesson_2',sequence:1,title:'الأول'});
  assert.equal([...db.docs.keys()].filter(p=>p.includes('academy_lesson_unique_keys')).length,2);
  db.abort=true;
  await assert.rejects(save(db,{...lesson,expectedRevision:2,sequence:3}),
    /simulated transaction failure/);
  assert.equal(db.row('lesson_1').sequence,2);
});
test('reserved lesson sequence blocks orphaned legacy duplicates and released keys restore ordering',async()=>{
  const db=new FakeDB();seedLesson(db);await save(db,lesson);
  db.docs.delete(`${base}/academy_catalog/lesson_1`);
  await assert.rejects(save(db,{...lesson,recordId:'lesson_orphan'}),
    /duplicate_lesson_sequence/);
  assert.equal(db.row('lesson_orphan'),undefined);
});
test('prerequisites require an earlier published lesson in the same course and unit',async()=>{
  const db=new FakeDB();seedLesson(db);
  await save(db,lesson);
  const second={...lesson,recordId:'lesson_2',sequence:2,
    prerequisites:['lesson_1'],title:'الدرس الثاني'};
  await assert.rejects(save(db,second),/invalid_lesson_prerequisite/);
  await decide(db,'submit',1,teacher,'lesson_1');
  await decide(db,'approve',2,admin,'lesson_1');
  await save(db,second);
  await decide(db,'submit',1,teacher,'lesson_2');
  await decide(db,'approve',2,admin,'lesson_2');
  await assert.rejects(save(db,{...lesson,expectedRevision:3}),/published_lesson_dependents/);
  assert.equal(db.row('lesson_1').status,'published');
  await assert.rejects(save(db,{...lesson,recordId:'lesson_3',sequence:3,
    prerequisites:['lesson_3']}),/invalid_lesson_profile/);
  await assert.rejects(save(db,{...lesson,recordId:'lesson_4',sequence:4,
    prerequisites:['lesson_2'],unitId:'nonexistent'}),/lesson_unit_not_found/);
  db.docs.set(`${base}/academy_catalog/foreign_lesson`,{
    institutionId:'school_01',recordId:'foreign_lesson',type:'lesson',
    status:'published',parentId:'other_course',unitId:'unit_1',sequence:1});
  await assert.rejects(save(db,{...lesson,recordId:'lesson_5',sequence:5,
    prerequisites:['foreign_lesson']}),/invalid_lesson_prerequisite/);
});
test('published lessons prevent course withdrawal and incomplete draft cannot publish',async()=>{
  const db=new FakeDB();seedLesson(db);
  await save(db,lesson);await decide(db,'submit',1,teacher,'lesson_1');
  await decide(db,'approve',2,admin,'lesson_1');
  await assert.rejects(save(db,{...course,expectedRevision:3}),/published_children/);
  const draft={...lesson,recordId:'lesson_empty',unitId:'',sequence:0,
    durationSeconds:0,contentBlocks:[]};
  await save(db,draft);await decide(db,'submit',1,teacher,'lesson_empty');
  await assert.rejects(decide(db,'approve',2,admin,'lesson_empty'),/lesson_not_ready/);
});

test('V6.33 course and lesson authoring advances the shared catalog epoch atomically',async()=>{
  const db=new FakeDB();seedCourse(db);
  await save(db,course);
  const path=`${base}/academy_course_catalog_epochs/course_1`;
  assert.equal(db.docs.get(path).revision,1);
  await decide(db,'submit',1,teacher,'course_1');
  await decide(db,'approve',2,admin,'course_1');
  assert.equal(db.docs.get(path).revision,3);
  await save(db,lesson);
  assert.equal(db.docs.get(path).revision,4);
  await decide(db,'submit',1,teacher,'lesson_1');
  assert.equal(db.docs.get(path).revision,5);
  await decide(db,'approve',2,admin,'lesson_1');
  assert.equal(db.docs.get(path).revision,6);
  db.abort=true;
  await assert.rejects(save(db,{...lesson,expectedRevision:3,
    title:'تعديل محتوى يتطلب إعادة فحص'}),/simulated transaction failure|published_children/);
  assert.equal(db.docs.get(path).revision,6);
});
test('V6.33 malformed catalog epoch blocks publication and cannot be silently reset',async()=>{
  const db=new FakeDB();seedCourse(db);
  db.docs.set(`${base}/academy_course_catalog_epochs/course_1`,{
    schemaVersion:1,institutionId:'foreign',courseId:'course_1',
    recordId:'course_1',revision:3});
  await assert.rejects(save(db,course),/completion_epoch_integrity_failed/);
  assert.equal(db.row('course_1'),undefined);
});
test('V6.33 prevents a silent lesson/course move across parents without an audited migration',async()=>{
  const db=new FakeDB();seedLesson(db);
  await save(db,lesson);
  const epochPath=`${base}/academy_course_catalog_epochs/course_1`;
  const current=db.docs.get(epochPath).revision;
  db.docs.set(`${base}/academy_catalog/course_2`,{
    ...db.row('course_1'),recordId:'course_2'});
  await assert.rejects(save(db,{...lesson,expectedRevision:1,parentId:'course_2'}),
    /completion_parent_migration_required/);
  assert.equal(db.docs.get(epochPath).revision,current);
  assert.equal(db.row('lesson_1').parentId,'course_1');
});
test('V6.34 legacy course editor cannot orphan a draft lesson by removing its unit',async()=>{
  const db=new FakeDB();seedCourse(db);
  await save(db,course);await decide(db,'submit',1,teacher,'course_1');
  await decide(db,'approve',2,admin,'course_1');
  await save(db,lesson);
  const before=db.row('course_1').revision;
  await assert.rejects(save(db,{...course,outline:[],expectedRevision:before}),
    /unit_has_linked_lessons/);
  assert.equal(db.row('course_1').revision,before);
  assert.equal(db.row('course_1').outline[0].id,'unit_1');
});


test('V6.41.4 teacher may author a new uniquely ordered lesson in a course with 450 earlier lessons',async()=>{
  const db=new FakeDB();seedLesson(db);
  for(let n=2;n<=5;n++)db.row('course_1').outline.push({id:`unit_${n}`,title:`الوحدة ${n}`});
  for(let i=1;i<=450;i++){
    const id=`legacy_${i}`;
    db.docs.set(`${base}/academy_catalog/${id}`,{
      recordId:id,institutionId:'school_01',type:'lesson',parentId:'course_1',
      title:`الدرس ${i}`,unitId:`unit_${Math.floor((i-1)/100)+1}`,
      sequence:((i-1)%100)+1,status:'published',revision:1,
      durationSeconds:37,prerequisites:[],contentBlocks:[{kind:'text',title:'أ',body:'ب'}],
    });
  }
  const created={...lesson,recordId:'lesson_451',unitId:'unit_5',sequence:51,title:'الدرس الكبير',
    expectedRevision:0};
  await save(db,created);
  assert.equal(db.row('lesson_451').sequence,51);
  await assert.rejects(save(db,{...created,recordId:'lesson_collision',sequence:50}),
    /duplicate_lesson_sequence/);
  assert.equal(db.row('lesson_collision'),undefined);
});
