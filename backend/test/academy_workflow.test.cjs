'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const {planEdit,planDecision,auditEvent,requiredParentType,
  assertPublishedParent,assertNoPublishedChildren}=require('../functions/academy_workflow_logic.cjs');
const teacher={uid:'t1',token:{email_verified:true,institutionId:'school_1',role:'teacher'}};
const admin={uid:'a1',token:{email_verified:true,institutionId:'school_1',role:'admin'}};
const input={institutionId:'school_1',recordId:'spec_1',type:'discipline',parentId:'field_1',title:' علوم ',expectedRevision:0};
test('teacher creates only draft with revision',()=>{const r=planEdit(teacher,input,null);assert.equal(r.status,'draft');assert.equal(r.revision,1);assert.equal(r.title,'علوم');});
test('reject stale revision',()=>assert.throws(()=>planEdit(teacher,input,{...input,revision:1}),/revision_conflict/));
test('reject cross institution',()=>assert.throws(()=>planEdit({...teacher,token:{...teacher.token,institutionId:'other'}},input,null),/unauthenticated/));
test('student cannot edit',()=>assert.throws(()=>planEdit({...teacher,token:{...teacher.token,role:'student'}},input,null),/permission_denied/));
test('submit and approve by different identities',()=>{const d=planEdit(teacher,input,null);const s=planDecision(teacher,{action:'submit',expectedRevision:1},d);assert.equal(s.status,'submitted');const p=planDecision(admin,{action:'approve',expectedRevision:2},s);assert.equal(p.status,'published');assert.equal(auditEvent('approve','a1',s,p).digest.length,64);});
test('editor cannot approve own submission',()=>{const editor={...admin,uid:'a1'};const d=planEdit(editor,input,null);const s=planDecision(editor,{action:'submit',expectedRevision:1},d);assert.throws(()=>planDecision(editor,{action:'approve',expectedRevision:2},s),/separation_of_duties/);});
test('reject approval without submission',()=>{const d=planEdit(teacher,input,null);assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:1},d),/invalid_transition/);});
const track={institutionId:'school_1',recordId:'track_1',type:'track',
  parentId:'spec_1',title:'هندسة الشبكات',description:'مسار مهني تطبيقي',
  entryRequirements:'أساسيات الحوسبة',learningOutcomes:['تكوين شبكة آمنة','اختبار الاتصال'],
  plannedHours:40,level:'intermediate',deliveryMode:'blended',expectedRevision:0};
test('track draft keeps structured authoring profile and published discipline parent',()=>{
  const row=planEdit(teacher,track,null);
  assert.equal(requiredParentType('track'),'discipline');
  assert.equal(row.parentId,'spec_1');
  assert.deepEqual(row.learningOutcomes,['تكوين شبكة آمنة','اختبار الاتصال']);
  assert.equal(row.plannedHours,40);
  assert.equal(row.level,'intermediate');
  assert.equal(row.deliveryMode,'blended');
  assert.equal(row.status,'draft');
});
test('incomplete track draft can be reviewed but not published',()=>{
  const row=planEdit(teacher,{...track,entryRequirements:'',learningOutcomes:[],plannedHours:0},null);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},row);
  assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:2},submitted),/track_not_ready/);
});
test('reviewer may approve a complete track, preserving independent decision',()=>{
  const row=planEdit(teacher,track,null);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},row);
  assert.equal(planDecision(admin,{action:'approve',expectedRevision:2},submitted).status,'published');
  assert.throws(()=>planDecision(teacher,{action:'approve',expectedRevision:2},submitted),/permission_denied/);
});
for(const [name,values] of [
  ['missing parent',{parentId:null}],['unsafe outcomes',{learningOutcomes:['x'.repeat(301)]}],
  ['too many outcomes',{learningOutcomes:Array(13).fill('outcome')}],
  ['invalid hours',{plannedHours:-2}],['invalid level',{level:'expert'}],
  ['invalid mode',{deliveryMode:'unknown'}],['invalid entry',{entryRequirements:'x'.repeat(2001)}],
]) test(`invalid track ${name} rejected before saving`,()=>
  assert.throws(()=>planEdit(teacher,{...track,...values},null),/invalid_payload/));
test('published child blocks withdrawal of a parent catalog record',()=>{
  assert.throws(()=>assertNoPublishedChildren([
    {recordId:'track_1',parentId:'spec_1',status:'published'}]),/published_children/);
  assert.doesNotThrow(()=>assertNoPublishedChildren([
    {recordId:'track_1',parentId:'spec_1',status:'draft'}]));
});
test('a track cannot reference drafts, fields, or missing specializations',()=>{
  const published={type:'discipline',status:'published'};
  assert.doesNotThrow(()=>assertPublishedParent('track',published));
  for(const bad of [null,{type:'field',status:'published'},
    {type:'discipline',status:'draft'},{type:'discipline',status:'submitted'}])
    assert.throws(()=>assertPublishedParent('track',bad),/parent_not_published/);
  assert.doesNotThrow(()=>assertPublishedParent('field',null));
  assert.throws(()=>assertPublishedParent('track',{
    type:'discipline',status:'published',institutionId:'school_02',recordId:'spec_1'},
    'school_01','spec_1'),/parent_not_published/);
});
test('educational departments are independent catalog records under a published field',()=>{
  const row=planEdit(teacher,{institutionId:'school_1',recordId:'dept_cs',
    type:'department',parentId:'field_1',title:'قسم الحاسوب',expectedRevision:0},null);
  assert.equal(row.type,'department');
  assert.equal(row.parentId,'field_1');
  assert.equal(requiredParentType('department'),'field');
});
test('specializations retain their field parent and optionally reference a department',()=>{
  const row=planEdit(teacher,{...input,departmentId:'dept_cs'},null);
  assert.equal(row.parentId,'field_1');
  assert.equal(row.departmentId,'dept_cs');
  assert.throws(()=>planEdit(teacher,{...input,departmentId:'../school_02'},null),/invalid_payload/);
});
const program={institutionId:'school_1',recordId:'program_1',type:'program',
  parentId:'track_1',title:'برنامج تطوير تطبيقات',expectedRevision:0,
  instructors:['أحمد',' سارة '],deliveryMode:'blended',
  startDate:'2026-12-01',endDate:'2027-02-01',enrollmentDeadline:'2026-11-30',
  seatCapacity:30,completionPercent:85,certificateTitle:'إتمام البرنامج'};
test('programs are scoped to a published track, with normalized bounded planning fields',()=>{
  const row=planEdit(teacher,program,null);
  assert.equal(requiredParentType('program'),'track');
  assert.equal(row.parentId,'track_1');
  assert.deepEqual(row.instructors,['أحمد','سارة']);
  assert.equal(row.seatCapacity,30);
  assert.equal(planDecision(admin,{action:'approve',expectedRevision:2},
    planDecision(teacher,{action:'submit',expectedRevision:1},row)).status,'published');
});
test('incomplete program drafts cannot be published as institutional offerings',()=>{
  const row=planEdit(teacher,{...program,instructors:[],startDate:'',
    completionPercent:null},null);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},row);
  assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:2},submitted),
    /program_not_ready/);
});
for(const [name,changes] of [
  ['invalid day',{startDate:'2026-02-30'}],
  ['non leap February',{startDate:'2026-02-29'}],
  ['zero year',{endDate:'0000-01-01'}],
  ['inverted dates',{startDate:'2027-03-01'}],
  ['late registration',{enrollmentDeadline:'2027-03-01'}],
  ['invalid mode',{deliveryMode:'unknown'}],
  ['too many seats',{seatCapacity:100001}],
  ['fractional seats',{seatCapacity:1.5}],
  ['bad percent',{completionPercent:101}],
  ['duplicate instructors',{instructors:['أحمد',' أحمد ']}],
  ['wrong instructor type',{instructors:['أحمد',5]}],
  ['long certificate',{certificateTitle:'x'.repeat(121)}],
  ['unexpected parent',{parentId:'../other'}],
]) test(`program ${name} is rejected before saving`,()=>{
  assert.throws(()=>planEdit(teacher,{...program,...changes},null),/invalid_payload/);
});
test('leap-day programmes are valid and programme parent must remain the same institution',()=>{
  const row=planEdit(teacher,{...program,startDate:'2028-02-29',
    endDate:'2028-03-01',enrollmentDeadline:'2028-02-28'},null);
  assert.equal(row.startDate,'2028-02-29');
  assert.throws(()=>assertPublishedParent('program',
    {type:'track',status:'published',recordId:'track_1',institutionId:'other_school'},
    'school_1','track_1'),/parent_not_published/);
});
test('legacy program drafts allow absent planning fields but still require them to publish',()=>{
  const row=planEdit(teacher,{institutionId:'school_1',recordId:'old_program',
    type:'program',parentId:'track_1',title:'قديم',expectedRevision:0},null);
  assert.equal(row.seatCapacity,null);
  assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:2},
    planDecision(teacher,{action:'submit',expectedRevision:1},row)),/program_not_ready/);
});
const department={institutionId:'school_1',recordId:'dept_cs',type:'department',
  parentId:'field_1',title:'قسم علوم الحاسوب',departmentCode:'CS-01',
  academicOwner:'اللجنة العلمية',mission:'تعليم الحوسبة التطبيقية',
  learningObjectives:['بناء البرمجيات','أخلاقيات البيانات'],studentCapacity:180,
  reviewCycleMonths:12,language:'bilingual',departmentColor:'#123ABC',
  departmentKeywords:['الحوسبة','البرمجة'],expectedRevision:0};
test('department academic profile is normalized and preserved for review',()=>{
  const row=planEdit(teacher,department,null);
  assert.equal(row.departmentCode,'CS-01');
  assert.equal(row.studentCapacity,180);
  assert.equal(row.reviewCycleMonths,12);
  assert.deepEqual(row.learningObjectives,['بناء البرمجيات','أخلاقيات البيانات']);
  assert.equal(planDecision(admin,{action:'approve',expectedRevision:2},
    planDecision(teacher,{action:'submit',expectedRevision:1},row)).status,'published');
});
test('incomplete department drafts cannot be approved as published departments',()=>{
  const row=planEdit(teacher,{...department,mission:'',learningObjectives:[]},null);
  const readyForReview=planDecision(teacher,{action:'submit',expectedRevision:1},row);
  assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:2},readyForReview),
    /department_not_ready/);
});
for(const [name,changes] of [
  ['code',{departmentCode:'unsafe/code'}],
  ['owner',{academicOwner:'x'.repeat(181)}],
  ['mission',{mission:'x'.repeat(2001)}],
  ['objectives',{learningObjectives:Array(13).fill('x')}],
  ['long objective',{learningObjectives:['x'.repeat(301)]}],
  ['capacity',{studentCapacity:1000001}],
  ['review cycle',{reviewCycleMonths:0}],
  ['language',{language:'other'}],
  ['color',{departmentColor:'blue'}],
  ['keywords',{departmentKeywords:Array(21).fill('tag')}],
]) test(`invalid department profile ${name} is rejected`,()=>{
  assert.throws(()=>planEdit(teacher,{...department,...changes},null),/invalid_department_profile/);
});
const course={institutionId:'school_1',recordId:'course_web',type:'course',
  parentId:'program_1',title:'تطوير الويب',courseCode:'WEB-101',
  entryRequirements:'مبادئ الحاسوب',learningOutcomes:['إنشاء واجهة','اختبار التطبيق'],
  instructors:['أمل'],level:'beginner',deliveryMode:'blended',completionPercent:80,
  outline:[{id:'unit_1',title:'أساسيات HTML',outcome:'صفحة سليمة',durationSeconds:3601},
    {id:'unit_2',title:'CSS',outcome:'تنسيق متجاوب',durationSeconds:120}],expectedRevision:0};
test('governed course stores stable unit outlines and exact seconds',()=>{
  const row=planEdit(teacher,course,null);
  assert.equal(requiredParentType('course'),'program');
  assert.equal(row.plannedSeconds,3721);
  assert.equal(row.outline[0].durationSeconds,3601);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},row);
  assert.equal(planDecision(admin,{action:'approve',expectedRevision:2},submitted).status,'published');
  assert.throws(()=>planDecision({...admin,uid:teacher.uid},
    {action:'approve',expectedRevision:2},submitted),/separation_of_duties/);
});
const lesson={institutionId:'school_1',recordId:'lesson_web',type:'lesson',
  parentId:'course_web',title:'مدخل البرمجة',unitId:'u_1',sequence:1,
  durationSeconds:61,prerequisites:[],contentBlocks:[
    {kind:'text',title:'التعريف',body:'مقدمة مبسطة للطالب.'},
    {kind:'link',title:'مصدر',url:'https://example.org/reference'}],expectedRevision:0};
test('lesson accepts bounded content and precise seconds through independent review',()=>{
  const row=planEdit(teacher,lesson,null);
  assert.equal(requiredParentType('lesson'),'course');
  assert.equal(row.durationSeconds,61);
  assert.equal(row.contentBlocks.length,2);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},row);
  assert.equal(planDecision(admin,{action:'approve',expectedRevision:2},submitted).status,'published');
});
test('incomplete lesson is a valid draft but cannot be approved',()=>{
  const draft=planEdit(teacher,{...lesson,unitId:'',sequence:0,
    durationSeconds:0,contentBlocks:[]},null);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},draft);
  assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:2},submitted),
    /lesson_not_ready/);
});
for(const [label,update] of [
  ['fractional duration',{durationSeconds:1.2}],
  ['invalid sequence',{sequence:101}],
  ['self prerequisite',{prerequisites:['lesson_web']}],
  ['duplicate prerequisite',{prerequisites:['lesson_1','lesson_1']}],
  ['html/javascript link',{contentBlocks:[{kind:'link',title:'رابط',url:'javascript:alert(1)'}]}],
  ['plain http link',{contentBlocks:[{kind:'video',title:'مقطع',url:'http://example.org/a'}]}],
  ['local link',{contentBlocks:[{kind:'file',title:'ملف',url:'https://127.0.0.1/f'}]}],
  ['oversize text',{contentBlocks:[{kind:'text',title:'شرح',body:'x'.repeat(3001)}]}],
  ['extra content keys',{contentBlocks:[{kind:'text',title:'شرح',body:'نص',html:'<b>'}]}],
  ['too many blocks',{contentBlocks:Array(21).fill({kind:'text',title:'أ',body:'ب'})}],
])test(`lesson ${label} rejected by server`,()=>{
  assert.throws(()=>planEdit(teacher,{...lesson,...update},null),
    /invalid_lesson_(profile|content)/);
});
test('course draft is allowed without syllabus but cannot publish',()=>{
  const row=planEdit(teacher,{...course,courseCode:'',outline:[],
    learningOutcomes:[],instructors:[],completionPercent:null},null);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},row);
  assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:2},submitted),
    /course_not_ready/);
});
for(const [label,changes,pattern] of [
  ['bad code',{courseCode:'a/b'},/invalid_course_profile/],
  ['duplicate instructors',{instructors:['أمل',' أمل ']},/invalid_course_profile/],
  ['bad module ID',{outline:[{...course.outline[0],id:'../bad'}]},/invalid_course_outline/],
  ['duplicate module IDs',{outline:[course.outline[0],course.outline[0]]},/invalid_course_outline/],
  ['unknown module key',{outline:[{...course.outline[0],url:'https://x'}]},/invalid_course_outline/],
  ['fractional seconds',{outline:[{...course.outline[0],durationSeconds:1.2}]},/invalid_course_outline/],
  ['too many modules',{outline:Array.from({length:101},(_,i)=>
    ({...course.outline[0],id:`u_${i}`}))},/invalid_course_profile/],
  ['unsupported mode',{deliveryMode:'satellite'},/invalid_course_profile/],
])test(`course ${label} fails strict validation`,()=>{
  assert.throws(()=>planEdit(teacher,{...course,...changes},null),pattern);
});
