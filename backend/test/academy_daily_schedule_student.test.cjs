'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_training_assignments_logic.cjs');
const H=require('../functions/academy_lesson_completion_logic.cjs');
const T=require('../functions/academy_training_assignments_transaction.cjs');
const Course=require('../functions/academy_course_progress_transaction.cjs');
// Fixtures replace only admission/enrollment ancestry. Production week logic,
// progress, immutable lesson decision receipts and prerequisite checks run intact.
T.learner=async()=>({proof:{enrollmentRecordId:'enroll_1'}});
Course.courseAncestry=async(_tx,root)=>({course:root.db.course(),department:{recordId:'dept_1'}});
const W=require('../functions/academy_week_control_logic.cjs');
const R=require('../functions/academy_week_control_transaction.cjs');
const S=require('../functions/academy_daily_schedule_transaction.cjs');
const inst='academy_inst',base=`institutions/${inst}`;
const author={uid:'teacher_1',token:{institutionId:inst,role:'teacher',email_verified:true}};
const admin={uid:'admin_1',token:{institutionId:inst,role:'admin',email_verified:true}};
const student={uid:'student_1',token:{institutionId:inst,role:'student',email_verified:true}};
const Department=require('../functions/academy_department_enterprise_transaction.cjs');
const DeptLogic=require('../functions/academy_department_enterprise_logic.cjs');
class Query{
  constructor(db,path,filters=[],limit=Infinity){Object.assign(this,{db,path,filters,count:limit,isQuery:true});}
  where(field,op,value){return new Query(this.db,this.path,[...this.filters,{field,op,value}],this.count);}
  limit(n){return new Query(this.db,this.path,this.filters,n);}
}
class DB{
  constructor(){this.docs=new Map();this.seq=0;
    const course={recordId:'course_1',institutionId:inst,type:'course',revision:5,
      status:'published',lastEditorUid:author.uid,
      outline:[{id:'unit_1',title:'الوحدة الأولى'},{id:'unit_2',title:'الوحدة الثانية'}]};
    this.put('academy_catalog/course_1',course);
    for(const [id,unitId] of [['lesson_1','unit_1'],['lesson_2','unit_2']])
      this.put(`academy_catalog/${id}`,{recordId:id,type:'lesson',parentId:'course_1',
        institutionId:inst,unitId,title:id,revision:3,status:'published',durationSeconds:80,sequence:1});
    this.put(`academy_department_access/${Department.accessKey('dept_1',admin.uid)}`,
      {departmentId:'dept_1',userUid:admin.uid,active:true,rights:['view','approve']});
  }
  put(rel,data){this.docs.set(`${base}/${rel}`,structuredClone(data));}
  course(){return this.docs.get(`${base}/academy_catalog/course_1`);}
  doc(path){const db=this;return {path,id:path.split('/').at(-1),db,
    collection(name){return db.collection(`${path}/${name}`);}};}
  collection(path){return {doc:id=>this.doc(`${path}/${id||`auto_${++this.seq}`}`),
    where:(f,o,v)=>new Query(this,path).where(f,o,v)};}
  snap(ref){const row=this.docs.get(ref.path);return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};}
  query(ref){const docs=[...this.docs.entries()].filter(([path,row])=>
    path.startsWith(`${ref.path}/`)&&!path.slice(ref.path.length+1).includes('/')&&
    ref.filters.every(({field,value})=>row[field]===value)).slice(0,ref.count)
    .map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
    return {docs,size:docs.length};}
  async runTransaction(fn){const pending=[];const tx={get:async r=>r.isQuery?this.query(r):this.snap(r),
    create:(r,data)=>pending.push(['create',r.path,data]),
    update:(r,data)=>pending.push(['update',r.path,data]),
    set:(r,data)=>pending.push(['set',r.path,data])};
    const result=await fn(tx);
    for(const [kind,path,data] of pending)this.docs.set(path,
      kind==='update'?{...this.docs.get(path),...data}:structuredClone(data));
    return result;
  }
  approveLesson(id,status='approved'){
    const recordId=H.entryId('lesson','course_1',id,'cohort_1','enroll_1',student.uid);
    const row={recordId,kind:'lesson',institutionId:inst,courseId:'course_1',lessonId:id,
      studentUid:student.uid,cohortId:'cohort_1',enrollmentRecordId:'enroll_1',
      lessonRevision:3,courseRevision:5,status,revision:1};
    this.put(`academy_lesson_completions/${recordId}`,row);
    this.put(`academy_lesson_completion_audit/${recordId}_r1`,{
      recordId,revision:1,digest:L.digest(row)});
    return recordId;
  }
}
const planWeek=(id='week_1',unit='unit_1',order=1,links=['lesson_1'],prev='')=>({
  weekId:id,unitId:unit,order,title:`الأسبوع التعليمي ${order}`,outcome:'التحكم في الجدول',
  mode:'published',startOn:'',endOn:'',targetSeconds:100,points:10,
  lessonIds:links,requiresPreviousWeek:!!prev,previousWeekId:prev});
const timeSlot=(id,extra={})=>({id,type:'lesson',startSecond:3600,endSecond:3601,
  track:'main',title:'حصة تطوير برمجية',description:'نشاط أسبوعي',location:'A',
  lessonId:'lesson_1',color:'gold',visible:true,points:10,reminderBeforeSeconds:0,...extra});
const plan=(items,mode='published')=>({mode,title:'جدول الطلاب الأسبوعي',
  timezone:'Asia/Aden',notes:'أيام الدراسة',exceptions:[],
  days:Array.from({length:7},(_,day)=>({day,enabled:true,title:'اليوم',notes:'',
    slots:day===0?items:[]}))});
async function setup({previous=false,mode='published',items=[timeSlot('public_1')],
  dated=false,seed=null}={}){
  const db=new DB();
  if(seed)seed(db);
  const weeks=previous?[planWeek(),planWeek('week_2','unit_2',2,['lesson_2'],'week_1')]:[planWeek()];
  if(dated)for(const week of weeks){week.startOn='2026-11-23';week.endOn='2026-11-30';}
  for(const week of weeks){
    const p=await R.propose({db,auth:author,input:{institutionId:inst,
      courseId:'course_1',week,expectedCourseRevision:5,expectedWeekRevision:0,
      reason:'تطوير الخطة الأسبوعية للطلاب'}});
    await R.decide({db,auth:admin,input:{institutionId:inst,courseId:'course_1',
      requestId:p.requestId,action:'approve',expectedRevision:1}});
  }
  for(const week of weeks){
    const lessonId=week.weekId==='week_2'?'lesson_2':'lesson_1';
    const body=week.weekId==='week_2'?[timeSlot('second_week',{lessonId})]:items;
    const p=await S.propose({db,auth:author,input:{institutionId:inst,
      courseId:'course_1',weekId:week.weekId,expectedWeekRevision:1,
      expectedScheduleRevision:0,plan:plan(body,mode),
      reason:'الجدول التفصيلي اليومي للأسبوع'}});
    await S.decide({db,auth:admin,input:{institutionId:inst,courseId:'course_1',
      weekId:week.weekId,requestId:p.requestId,action:'approve',expectedRevision:1}});
  }
  return db;
}
const input=(weekId='week_1')=>({institutionId:inst,courseId:'course_1',weekId,
  cohortId:'cohort_1'});
test('student with verified enrollment receives only visible daily entries',async()=>{
  const db=await setup({items:[timeSlot('public_1'),timeSlot('secret_1',{
    title:'جلسة تحضير خاصة',startSecond:3700,endSecond:3800,visible:false})]});
  const result=await S.student({db,input:input(),auth:student});
  assert.equal(result.plan.days[0].slots.length,1);
  assert.equal(result.plan.days[0].slots[0].id,'public_1');
  assert.equal(JSON.stringify(result).includes('جلسة تحضير خاصة'),false);
});
test('student does not see hidden or draft week daily planners',async()=>{
  for(const mode of ['hidden','draft','archived']){
    const db=await setup({mode});
    const result=await S.student({db,input:input(),auth:student});
    assert.equal(result.plan,null);
  }
});
test('student session may not use a different institution',async()=>{
  const db=await setup();
  await assert.rejects(S.student({db,input:input(),auth:{...student,
    token:{...student.token,institutionId:'other_institution'}}}),/permission_denied/);
});
test('student cannot see a follow-on week without approved prerequisite lessons',async()=>{
  const db=await setup({previous:true});
  await assert.rejects(S.student({db,input:input('week_2'),auth:student}),/week_prerequisite_required/);
  db.approveLesson('lesson_1');
  const result=await S.student({db,input:input('week_2'),auth:student});
  assert.equal(result.plan.days[0].slots[0].lessonId,'lesson_2');
});
test('linked lesson revision changing suppresses link ID, not student schedule',async()=>{
  const db=await setup();db.docs.get(`${base}/academy_catalog/lesson_1`).revision=4;
  const result=await S.student({db,input:input(),auth:student});
  assert.equal(result.plan.days[0].slots.length,0);
});
test('weekly plan hidden after schedule approval denies all student timetable reads',async()=>{
  const db=await setup();const next=planWeek();next.mode='hidden';
  const p=await R.propose({db,auth:author,input:{institutionId:inst,courseId:'course_1',
    week:next,expectedCourseRevision:5,expectedWeekRevision:1,
    reason:'إيقاف الأسبوع من برنامج الطلاب'}});
  await R.decide({db,auth:admin,input:{institutionId:inst,courseId:'course_1',
    requestId:p.requestId,action:'approve',expectedRevision:1}});
  await assert.rejects(S.student({db,input:input(),auth:student}),/schedule_week_not_open/);
});
test('student response is limited to planner; not attendance, points ledger, or answer keys',async()=>{
  const db=await setup();const out=await S.student({db,input:input(),auth:student});
  assert.ok(out.scope.includes('not_direct_lesson'));
  assert.equal('attendance' in out,false);
  assert.equal('quizAnswerKey' in out,false);
});


function putOfficial(db,id,type,current){
  const row={recordId:id,institutionId:inst,departmentId:'dept_1',type,
    revision:1,workflowStatus:'approved',current:{active:true,...current}};
  db.put(`academy_department_records/${id}`,row);
  db.put(`academy_department_audit/${id}_r1`,{
    recordId:id,institutionId:inst,departmentId:'dept_1',revision:1,
    digest:DeptLogic.digestState(row)});
}
function setupOfficial(db){
  putOfficial(db,'staff_1','staff',{title:'المعلم',role:'teacher',userUid:author.uid});
  putOfficial(db,'room_1','resource',{title:'قاعة',kind:'classroom'});
  putOfficial(db,'cohort_1','cohort',{title:'الشعبة'});
  putOfficial(db,'term_1','term',{title:'الفصل',startDate:'2026-11-01',
    endDate:'2026-12-31',timeZone:'Asia/Aden'});
  putOfficial(db,'session_1','session',{title:'الحصة',termId:'term_1',
    cohortId:'cohort_1',staffId:'staff_1',resourceId:'room_1',
    weekday:1,startMinute:540,endMinute:600});
}
test('V6.42 student sees a verified official-linked slot without staff/resource identifiers',async()=>{
  const db=await setup({dated:true,seed:setupOfficial,items:[timeSlot('linked_1',{
    startSecond:32400,endSecond:36000,staffId:'staff_1',resourceId:'room_1',
    cohortId:'cohort_1',sessionId:'session_1'})]});
  const result=await S.student({db,auth:student,input:input(),
    now:()=>new Date('2026-11-24T09:30:00Z')});
  assert.equal(result.plan.days[0].slots.length,1);
  for(const key of ['staffId','cohortId','resourceId','sessionId'])
    assert.equal(key in result.plan.days[0].slots[0],false);
});
test('V6.42 modifying an official session after planner approval invalidates student view',async()=>{
  const db=await setup({dated:true,seed:setupOfficial,items:[timeSlot('linked_1',{
    startSecond:32400,endSecond:36000,staffId:'staff_1',resourceId:'room_1',
    cohortId:'cohort_1',sessionId:'session_1'})]});
  const session=db.docs.get(`${base}/academy_department_records/session_1`);
  session.revision=2;session.current.startMinute=550;
  db.put(`academy_department_audit/session_1_r2`,{
    recordId:'session_1',institutionId:inst,departmentId:'dept_1',revision:2,
    digest:DeptLogic.digestState(session)});
  await assert.rejects(S.student({db,auth:student,input:input(),
    now:()=>new Date('2026-11-24T09:30:00Z')}),
    /schedule_official_session_mismatch/);
});
