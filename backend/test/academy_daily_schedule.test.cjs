'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const W=require('../functions/academy_week_control_logic.cjs');
const T=require('../functions/academy_week_control_transaction.cjs');
const S=require('../functions/academy_daily_schedule_logic.cjs');
const Daily=require('../functions/academy_daily_schedule_transaction.cjs');
const R=require('../functions/academy_schedule_resources.cjs');
const DeptLogic=require('../functions/academy_department_enterprise_logic.cjs');
const Department=require('../functions/academy_department_enterprise_transaction.cjs');
const inst='academy_inst',base=`institutions/${inst}`;
const actor=(uid,role)=>({uid,token:{institutionId:inst,role,email_verified:true}});
const author=actor('teacher_a','teacher'),reviewer=actor('admin_b','admin');
const student=actor('student_a','student'),other=actor('teacher_b','teacher');
class Query{
  constructor(db,path,filters=[],cursor=null,limit=Infinity){this.db=db;this.path=path;
    this.filters=filters;this.cursor=cursor;this.count=limit;this.isQuery=true;}
  where(field,op,value){return new Query(this.db,this.path,[...this.filters,{field,op,value}],this.cursor,this.count);}
  orderBy(field){if(field!=='__name__')throw Error('bad_test_order');return this;}
  startAfter(value){return new Query(this.db,this.path,this.filters,value,this.count);}
  limit(n){return new Query(this.db,this.path,this.filters,this.cursor,n);}
  async get(){return this.db.query(this);}
}
class DB{
  constructor(){this.docs=new Map();this.counter=0;this.abort=false;this.seed();}
  doc(path){const db=this;return {path,id:path.split('/').at(-1),
    collection(name){return db.collection(`${path}/${name}`);},
    get:async()=>this.snap(path)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id||`auto_${++this.counter}`}`),
    where:(field,op,value)=>new Query(this,path).where(field,op,value)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  snap(path){const data=this.docs.get(path);return data?
    {exists:true,data:()=>structuredClone(data)}:{exists:false};}
  query(q){const rows=[...this.docs.entries()].filter(([path,data])=>
    path.startsWith(`${q.path}/`)&&!path.substring(q.path.length+1).includes('/')&&
    q.filters.every(({field,op,value})=>op==='=='&&data[field]===value)&&
    (!q.cursor||path.split('/').at(-1)>q.cursor))
    .sort((a,b)=>a[0].localeCompare(b[0])).slice(0,q.count)
    .map(([path,data])=>({id:path.split('/').at(-1),data:()=>structuredClone(data)}));
    return {size:rows.length,docs:rows};}
  async runTransaction(callback){const actions=[];
    const tx={get:async r=>r.isQuery?this.query(r):this.snap(r.path),
      create:(r,row)=>actions.push(['create',r.path,row]),
      update:(r,row)=>actions.push(['update',r.path,row]),
      set:(r,row)=>actions.push(['set',r.path,row]),
      delete:r=>actions.push(['delete',r.path,null])};
    const response=await callback(tx);
    if(this.abort)throw Error('abort');
    for(const [action,path] of actions)if(action==='create'&&this.docs.has(path))throw Error('duplicate');
    for(const [action,path,row] of actions){if(action==='delete')this.docs.delete(path);
      else this.put(path,action==='update'?{...this.docs.get(path),...row}:row);}
    return response;
  }
  seed(){
    const row=(id,type,parentId,extra={})=>this.put(`${base}/academy_catalog/${id}`,
      {recordId:id,institutionId:inst,type,parentId,status:'published',revision:3,...extra});
    row('field_1','field',null);row('dept_1','department','field_1');
    row('spec_1','discipline','field_1',{departmentId:'dept_1'});
    row('track_1','track','spec_1');row('program_1','program','track_1');
    row('course_1','course','program_1',{revision:5,lastEditorUid:author.uid,
      outline:[{id:'unit_1',title:'الأولى',outcome:'إتقان',durationSeconds:200},
        {id:'unit_2',title:'الثانية',outcome:'إتقان',durationSeconds:200}]});
    for(const [id,unitId] of [['lesson_1','unit_1'],['lesson_2','unit_1'],['lesson_3','unit_2']])
      row(id,'lesson','course_1',{unitId,sequence:1,title:id,
        durationSeconds:100,prerequisites:[],contentBlocks:[{kind:'text',title:'نص',body:'شرح'}]});
    this.put(`${base}/academy_department_access/${Department.accessKey('dept_1',reviewer.uid)}`,
      {departmentId:'dept_1',userUid:reviewer.uid,active:true,rights:['view','approve']});
  }
  path(path){return `${base}/${path}`;}
  course(){return this.docs.get(this.path('academy_catalog/course_1'));}
  lesson(id='lesson_1'){return this.docs.get(this.path(`academy_catalog/${id}`));}
  request(id){return this.docs.get(this.path(`academy_week_change_requests/${id}`));}
  week(id){return this.docs.get(this.path(`academy_course_weeks/${W.key('course_1',id)}`));}
}


const weekPlan={weekId:'week_1',unitId:'unit_1',order:1,title:'الأسبوع التدريبي الأول',
  outcome:'أهداف الأسبوع',startOn:'2026-11-23',endOn:'2026-11-30',
  mode:'published',targetSeconds:800,points:20,lessonIds:['lesson_1','lesson_2'],
  requiresPreviousWeek:false,previousWeekId:''};
const slot=(id='slot_1',rest={})=>({id,type:'lesson',startSecond:32400,
  endSecond:32401,track:'main',title:'درس تطوير مهارات البرمجة',
  description:'مراجعة الأهداف',location:'القاعة أ',lessonId:'lesson_1',
  color:'gold',visible:true,points:20,reminderBeforeSeconds:60,...rest});
const days=()=>Array.from({length:7},(_,day)=>({day,enabled:true,
  title:`اليوم ${day+1}`,notes:'ملاحظات',slots:day===0?[slot()]:[]}));
const plan=(rest={})=>({title:'جدول فعاليات الأسبوع',timezone:'Asia/Aden',mode:'published',
  notes:'التعليم التفاعلي',days:days(),exceptions:[],...rest});
const args=(db,rest={})=>({institutionId:inst,courseId:'course_1',weekId:'week_1',
  expectedWeekRevision:db.week('week_1')?.revision||0,
  expectedScheduleRevision:db.docs.get(db.path('academy_daily_schedules/'+W.key('course_1','week_1')))?.revision||0,
  plan:plan(),reason:'خطة يومية متكاملة للدورة',...rest});
async function ready(){const db=new DB();const proposed=await T.propose({db,
  input:{institutionId:inst,courseId:'course_1',week:weekPlan,reason:'مخطط الأسبوع للأكاديمية',
    expectedCourseRevision:5,expectedWeekRevision:0},auth:author});
  await T.decide({db,input:{institutionId:inst,courseId:'course_1',requestId:proposed.requestId,
    action:'approve',expectedRevision:1},auth:reviewer});return db;}
async function propose(db,rest={},auth=author){return Daily.propose({db,input:args(db,rest),auth});}
async function decision(db,requestId,action='approve',auth=reviewer,rest={}){
  return Daily.decide({db,input:{institutionId:inst,courseId:'course_1',weekId:'week_1',
    requestId,action,expectedRevision:1,...rest},auth});}
const stored=(db)=>db.docs.get(db.path('academy_daily_schedules/'+W.key('course_1','week_1')));
test('teacher can propose a seven-day planner, only independent administrator can approve',async()=>{
  const db=await ready(),p=await propose(db);
  assert.equal(stored(db),undefined);
  await assert.rejects(decision(db,p.requestId,'approve',author),/permission_denied/);
  await decision(db,p.requestId);assert.equal(stored(db).revision,1);
  assert.equal(stored(db).plan.days.length,7);
  const rows=await Daily.list({db,input:args(db),auth:reviewer});
  assert.equal(rows.scheduleRevision,1);assert.equal(rows.counts.totalSeconds,1);
  assert.equal(rows.requests[0].status,'approved');
});
test('one-second event is supported without five-minute rounding',()=>{
  assert.equal(S.canonicalSlot(slot()).endSecond-S.canonicalSlot(slot()).startSecond,1);
});
test('overlap is rejected only on the same parallel track',()=>{
  const a=slot(),b=slot('slot_2',{startSecond:32400,endSecond:32500});
  assert.throws(()=>S.canonical(plan({days:days().map((r,i)=>i===0?{...r,slots:[a,b]}:r)}),weekPlan),/schedule_time_conflict/);
  assert.equal(S.canonical(plan({days:days().map((r,i)=>i===0?{...r,slots:[a,{...b,track:'group_a'}]}:r)}),weekPlan).days[0].slots.length,2);
});
test('two adjacent events do not conflict',()=>{
  const p=plan({days:days().map((r,i)=>i===0?{...r,slots:[slot(),slot('slot_2',{
    startSecond:32401,endSecond:32402})]}:r)});
  assert.equal(S.canonical(p,weekPlan).days[0].slots.length,2);
});
test('duplicate slot identities, lesson outside week, and missing linked lesson fail',()=>{
  const broken=(slots)=>plan({days:days().map((r,i)=>i===0?{...r,slots}:r)});
  assert.throws(()=>S.canonical(broken([slot(),slot()]),weekPlan),/schedule_duplicate_slot/);
  assert.throws(()=>S.canonical(broken([slot('slot_a',{lessonId:'lesson_3'})]),weekPlan),/schedule_lesson_not_in_week/);
  assert.throws(()=>S.canonical(broken([slot('slot_a',{lessonId:''})]),weekPlan),/schedule_lesson_link_required/);
});
test('unpublished lesson and hidden entry are not exposed as academic lesson links',async()=>{
  const db=await ready(),p=await propose(db);await decision(db,p.requestId);
  const planOut=S.studentPlan(stored(db).plan);
  assert.equal(planOut.days[0].slots.length,1);
  const cp=S.studentPlan(plan({days:days().map((r,i)=>i===0?{...r,
    slots:[slot('slot_public',{visible:true}),slot('slot_hidden',{
      visible:false,startSecond:32410,endSecond:32420})]}:r)}));
  assert.equal(cp.days[0].slots.length,1);
});
test('date exception replaces or cancels a day but must be inside the approved week',()=>{
  const p=plan({exceptions:[{date:'2026-11-24',closed:true,reason:'عطلة رسمية',slots:[]},
    {date:'2026-11-25',closed:false,reason:'تدريب خاص',slots:[slot()]}]});
  assert.equal(S.canonical(p,weekPlan).exceptions.length,2);
  assert.throws(()=>S.canonical(plan({exceptions:[{date:'2026-11-30',closed:true,reason:'عطلة',slots:[]}]}),weekPlan),/schedule_exception_invalid/);
  assert.throws(()=>S.canonical(plan({exceptions:[{date:'2026-11-23',closed:true,reason:'عطلة',slots:[slot()]}]}),weekPlan),/schedule_exception_invalid/);
});
test('invalid calendar dates, seconds, and extreme numbers reject',()=>{
  for(const candidate of [slot('x',{startSecond:-1}),slot('x',{endSecond:86401}),
    slot('x',{startSecond:3600,endSecond:3600}),slot('x',{color:'danger'}),
    slot('x',{points:1001})])assert.throws(()=>S.canonicalSlot(candidate));
  assert.equal(S.isoDay('2026-11-23'),0);
});
test('no-op proposal, stale revision and requests with modified payload reject',async()=>{
  const db=await ready(),p=await propose(db);await decision(db,p.requestId);
  await assert.rejects(propose(db),/schedule_no_changes/);
  await assert.rejects(propose(db,{expectedScheduleRevision:0,plan:plan({notes:'معدل'})}),/schedule_revision_conflict/);
  const next=await propose(db,{plan:plan({notes:'معدّل'})});
  db.docs.get(db.path('academy_daily_schedule_requests/'+next.requestId)).plan.title='عبث';
  await assert.rejects(decision(db,next.requestId),/schedule_request_integrity_failed/);
  assert.equal(stored(db).revision,1);
});
test('cancelling or rejecting a proposal does not modify approved timetable',async()=>{
  const db=await ready(),p=await propose(db);await decision(db,p.requestId);
  const changed=await propose(db,{plan:plan({title:'جدول محدث'})});
  await assert.rejects(decision(db,changed.requestId,'reject',reviewer,{decisionReason:'قصير'}),/schedule_rejection_reason_required/);
  await decision(db,changed.requestId,'reject',reviewer,{decisionReason:'التعديل يسبب تعارضًا مع الحصص'});
  const cancelled=await propose(db,{plan:plan({title:'مجدول مجدد'})});
  await decision(db,cancelled.requestId,'cancel',author);
  assert.equal(stored(db).plan.title,'جدول فعاليات الأسبوع');
});
test('ungranted administrator or other teacher cannot edit, approve or list plans',async()=>{
  const db=await ready();await assert.rejects(propose(db,{},student),/permission_denied/);
  await assert.rejects(propose(db,{},other),/permission_denied/);
  await assert.rejects(propose(db,{},actor('ungranted','admin')),/department_permission_denied/);
});
test('weekly plan revision update invalidates pending daily request',async()=>{
  const db=await ready(),p=await propose(db);
  const update=await T.propose({db,input:{institutionId:inst,courseId:'course_1',
    week:{...weekPlan,title:'تعديل الأسبوع'},reason:'تعديل خطة الأسبوع المعتمدة',
    expectedCourseRevision:5,expectedWeekRevision:1},auth:author});
  await T.decide({db,input:{institutionId:inst,courseId:'course_1',requestId:update.requestId,
    action:'approve',expectedRevision:1},auth:reviewer});
  await assert.rejects(decision(db,p.requestId),/schedule_week_revision_conflict/);
});
test('schedule receipt tampering and digest tampering block reads, edits and export',async()=>{
  const db=await ready(),p=await propose(db);await decision(db,p.requestId);
  const key=W.key('course_1','week_1');
  db.docs.get(db.path(`academy_daily_schedule_receipts/${key}_r1`)).digest='bad';
  await assert.rejects(Daily.list({db,input:args(db),auth:reviewer}),/schedule_receipt_integrity_failed/);
  db.docs.get(db.path(`academy_daily_schedule_receipts/${key}_r1`)).digest=stored(db).stateDigest;
  stored(db).plan.title='غير مدقق';
  await assert.rejects(Daily.report({db,input:args(db,{format:'csv'}),auth:reviewer}),/schedule_integrity_failed/);
});
test('CSV escapes formulas and includes both daily slots and exceptions',()=>{
  const p=S.canonical(plan({days:days().map((r,i)=>i===0?{...r,
    slots:[slot('slot_x',{title:'=cmd()',description:'";newline'})]}:r),
    exceptions:[{date:'2026-11-24',closed:true,reason:'العطلة',slots:[]}]}),weekPlan);
  const csv=S.csv(p,'course_1','week_1');
  assert.ok(csv.startsWith('﻿'));
  assert.ok(csv.includes("'=cmd()"));
  assert.ok(csv.includes('closed'));
});
test('staff CSV report has full seven days and no fabricated attendance or grades',async()=>{
  const db=await ready(),p=await propose(db);await decision(db,p.requestId);
  const report=await Daily.report({db,input:args(db,{format:'csv'}),auth:reviewer});
  assert.equal(report.statistics.days,7);assert.equal(report.statistics.slots,1);
  assert.ok(report.csv.includes('durationSeconds'));
  assert.ok(report.scope.includes('not_student_attendance'));
});
test('hidden or archived timetable is a valid staff workflow state',()=>{
  for(const mode of ['draft','published','hidden','archived'])
    assert.equal(S.canonical(plan({mode}),weekPlan).mode,mode);
});
test('approved draft can be changed into a published timetable by separate review',async()=>{
  const db=await ready();const first=await propose(db,{plan:plan({mode:'draft'})});
  await decision(db,first.requestId);
  const second=await propose(db,{plan:plan({mode:'published'})});
  await decision(db,second.requestId);
  assert.equal(stored(db).revision,2);assert.equal(stored(db).plan.mode,'published');
});
test('unauthorized user never gets timetable event metadata',async()=>{
  const db=await ready(),p=await propose(db);await decision(db,p.requestId);
  await assert.rejects(Daily.list({db,input:args(db),auth:student}),/permission_denied/);
  await assert.rejects(Daily.report({db,input:args(db,{format:'csv'}),auth:student}),/permission_denied/);
});
test('approved report response contains only planned sessions, not student identities',async()=>{
  const db=await ready(),p=await propose(db);await decision(db,p.requestId);
  const response=await Daily.report({db,input:args(db),auth:reviewer});
  assert.equal(response.statistics.slots,1);
  assert.equal(JSON.stringify(response).includes('studentUid'),false);
  assert.equal(JSON.stringify(response).includes('enrollmentRecordId'),false);
});
test('slot length and weekday count are bounded',()=>{
  assert.throws(()=>S.canonical(plan({days:days().slice(0,6)}),weekPlan),/invalid_daily_schedule/);
  assert.throws(()=>S.canonical(plan({days:days().map((day,i)=>i===0?{
    ...day,slots:Array.from({length:25},(_,i)=>slot(`slot_${i}`,{
      startSecond:i*2,endSecond:i*2+1}))}:day)}),weekPlan),/schedule_slot_limit/);
});

test('a published timetable cannot refer to a currently draft or stale linked lesson',async()=>{
  const db=await ready(),p=await propose(db);
  db.lesson('lesson_1').status='draft';
  await assert.rejects(decision(db,p.requestId),/schedule_lesson_changed/);
  assert.equal(stored(db),undefined);
});
test('a published timetable must not reveal lesson linked as unpublished in week receipt',async()=>{
  const db=await ready(),p=await propose(db);
  const week=db.week('week_1');week.links[0].status='draft';
  week.stateDigest=W.weekStateDigest(week);
  const receipt=db.docs.get(db.path(`academy_course_week_receipts/${week.recordId}_r1`));
  receipt.stateDigest=week.stateDigest;
  await assert.rejects(decision(db,p.requestId),/schedule_lesson_not_published/);
});
test('bad timezone is rejected at canonicalization before storing',()=>{
  assert.throws(()=>S.canonical(plan({timezone:'Fake/Clock'}),weekPlan),/schedule_timezone_invalid/);
});


// V6.42 — audited official resource binding + atomic cross-plan day reservations.
function liveResource(db,id,type,details={}){
  const row={recordId:id,institutionId:inst,departmentId:'dept_1',type,
    revision:1,workflowStatus:'approved',current:{active:true,title:id,
      ...(type==='staff'?{role:'teacher',userUid:'teacher_a'}:{}),
      ...(type==='resource'?{kind:'classroom'}:{}),
      ...details}};
  db.put(db.path(`academy_department_records/${id}`),row);
  db.put(db.path(`academy_department_audit/${id}_r1`),{
    recordId:id,revision:1,institutionId:inst,departmentId:'dept_1',
    digest:DeptLogic.digestState(row)});
  return row;
}
function resourcePlan(options={}){
  return plan({days:days().map((day,i)=>i===0?{...day,slots:[slot('slot_reserved',{
    staffId:'staff_1',resourceId:'room_1',cohortId:'cohort_1',...options})]}:day)});
}
function seedResources(db){
  liveResource(db,'staff_1','staff');
  liveResource(db,'cohort_1','cohort');
  liveResource(db,'room_1','resource');
}
const ledger=(db,kind,id,date='2026-11-23')=>db.docs.get(db.path(
  `academy_schedule_resource_days/${R.ledgerId(inst,kind,id,date)}`));
test('V6.42 approved timetable reserves audited cohort, staff, and room without double booking',async()=>{
  const db=await ready();seedResources(db);
  const req=await propose(db,{plan:resourcePlan()});
  const out=await decision(db,req.requestId);
  assert.equal(out.reservedResourceDays,3);
  for(const [kind,id] of [['cohort','cohort_1'],['staff','staff_1'],['resource','room_1']]){
    const item=ledger(db,kind,id);assert.equal(item.bookings.length,1);
    assert.equal(item.digest,R.digest(item));
  }
  const studentPlan=S.studentPlan(stored(db).plan);
  for(const key of ['cohortId','staffId','resourceId'])
    assert.equal(key in studentPlan.days[0].slots[0],false);
});
test('V6.42 overlapping parallel tracks cannot double-book the same official teacher or room',async()=>{
  const db=await ready();seedResources(db);
  const bad=resourcePlan();bad.days[0].slots.push(slot('parallel_slot',{
    track:'parallel',staffId:'staff_1',resourceId:'room_1',cohortId:'cohort_1',
    startSecond:32400,endSecond:32401}));
  const req=await propose(db,{plan:bad});
  await assert.rejects(decision(db,req.requestId),/schedule_resource_conflict/);
  assert.equal(stored(db),undefined);
  assert.equal(ledger(db,'resource','room_1'),undefined);
});
test('V6.42 a changed start/end occupying an old booking releases the former claim after approval',async()=>{
  const db=await ready();seedResources(db);
  const first=await propose(db,{plan:resourcePlan()});await decision(db,first.requestId);
  const second=await propose(db,{plan:resourcePlan({startSecond:32500,endSecond:32600})});
  await decision(db,second.requestId);
  assert.equal(ledger(db,'resource','room_1').bookings[0].startSecond,32500);
  assert.equal(stored(db).revision,2);
});
test('V6.42 hiding an approved timetable releases all three authoritative bookings',async()=>{
  const db=await ready();seedResources(db);
  const first=await propose(db,{plan:resourcePlan()});await decision(db,first.requestId);
  const second=await propose(db,{plan:{...resourcePlan(),mode:'hidden'}});
  await decision(db,second.requestId);
  assert.equal(ledger(db,'cohort','cohort_1'),undefined);
  assert.equal(ledger(db,'staff','staff_1'),undefined);
  assert.equal(ledger(db,'resource','room_1'),undefined);
});
test('V6.42 unsigned room records and tampered room ledgers are rejected, never silently overwritten',async()=>{
  const db=await ready();seedResources(db);
  db.docs.delete(db.path('academy_department_audit/room_1_r1'));
  const invalid=await propose(db,{plan:resourcePlan()});
  await assert.rejects(decision(db,invalid.requestId),/schedule_resource_audit_failed/);
  // Restore the audited resource and approve the first request.
  liveResource(db,'room_1','resource');await decision(db,invalid.requestId);
  ledger(db,'resource','room_1').bookings[0].endSecond=22222;
  const changed=await propose(db,{plan:resourcePlan({points:21})});
  await assert.rejects(decision(db,changed.requestId),/schedule_resource_integrity_failed/);
});
test('V6.42 external timezones for the same resource/day are rejected rather than miscompared',async()=>{
  const db=await ready();seedResources(db);
  const first=await propose(db,{plan:resourcePlan()});await decision(db,first.requestId);
  const repl=await propose(db,{plan:{...resourcePlan(),timezone:'UTC'}});
  await assert.rejects(decision(db,repl.requestId),/schedule_resource_timezone_conflict/);
});
test('V6.42 one-way ICS feed includes calendar dates, seconds, escaping, and exception replacements',async()=>{
  const db=await ready();const req=await propose(db);await decision(db,req.requestId);
  const result=await Daily.report({db,input:args(db,{format:'ics'}),auth:reviewer});
  assert.match(result.ics,/BEGIN:VCALENDAR\r\n/);
  assert.match(result.ics,/DTSTART;TZID=Asia\/Aden:20261123T090000/);
  assert.match(result.ics,/DTEND;TZID=Asia\/Aden:20261123T090001/);
  assert.equal(result.ics.split('BEGIN:VEVENT').length,2);
  const x=resourcePlan({title:'Meeting\nBEGIN:VEVENT\nCITY,GA;HQ'});
  const ics=S.icsCalendar(x,weekPlan,'course_1','week_1');
  assert.match(ics,/\\nBEGIN:VEVENT\\n/);
  assert.equal(ics.split('\r\nBEGIN:VEVENT\r\n').length,2);
});
test('V6.42 physical reservations require a real bounded weekly date window',async()=>{
  const db=await ready();seedResources(db);
  const noDates={...weekPlan,startOn:'',endOn:''};
  const first=await T.propose({db,input:{institutionId:inst,courseId:'course_1',
    week:noDates,reason:'تعديل مواعيد الأسبوع المعتمدة',expectedCourseRevision:5,
    expectedWeekRevision:1},auth:author});
  await T.decide({db,input:{institutionId:inst,courseId:'course_1',requestId:first.requestId,
    action:'approve',expectedRevision:1},auth:reviewer});
  const req=await propose(db,{plan:resourcePlan()});
  await assert.rejects(decision(db,req.requestId),/schedule_resource_dates_required/);
});

async function addOtherCourse(db,{startOn='2026-11-23',endOn='2026-11-30'}={}){
  db.put(db.path('academy_catalog/course_2'),{
    ...db.course(),recordId:'course_2',parentId:'program_1',lastEditorUid:author.uid,
    revision:5});
  db.put(db.path('academy_catalog/lesson_other'),{
    ...db.lesson(),recordId:'lesson_other',parentId:'course_2',title:'درس دورة أخرى'});
  const week={...weekPlan,weekId:'week_other',lessonIds:['lesson_other'],
    startOn,endOn};
  const p=await T.propose({db,auth:author,input:{institutionId:inst,
    courseId:'course_2',week,reason:'مراجعة أسبوع لدورة أخرى في نفس القاعة',
    expectedCourseRevision:5,expectedWeekRevision:0}});
  await T.decide({db,auth:reviewer,input:{institutionId:inst,courseId:'course_2',
    requestId:p.requestId,action:'approve',expectedRevision:1}});
  const otherPlan=resourcePlan();otherPlan.days[0].slots[0].lessonId='lesson_other';
  const input={institutionId:inst,courseId:'course_2',weekId:'week_other',
    expectedWeekRevision:1,expectedScheduleRevision:0,
    plan:otherPlan,reason:'تجهيز جدول مستقل للدورة الثانية'};
  return {week,input};
}
test('V6.42 independent course cannot reuse booked staff, room and cohort at overlapping time',async()=>{
  const db=await ready();seedResources(db);
  const first=await propose(db,{plan:resourcePlan()});await decision(db,first.requestId);
  const {input}=await addOtherCourse(db);
  const second=await Daily.propose({db,auth:author,input});
  await assert.rejects(Daily.decide({db,auth:reviewer,input:{institutionId:inst,
    courseId:'course_2',weekId:'week_other',requestId:second.requestId,
    expectedRevision:1,action:'approve'}}),/schedule_resource_conflict/);
  assert.equal(ledger(db,'resource','room_1').bookings.length,1);
  assert.equal(db.docs.get(db.path('academy_daily_schedules/'+W.key('course_2','week_other'))),undefined);
});
test('V6.42 read-only preflight reveals live resource conflicts without changing approved plans',async()=>{
  const db=await ready();seedResources(db);
  const existing=await propose(db,{plan:resourcePlan()});await decision(db,existing.requestId);
  const {input}=await addOtherCourse(db);
  await assert.rejects(Daily.preview({db,auth:author,input}),/schedule_resource_conflict/);
  const all=await Daily.preview({db,auth:author,input:{...input,
    plan:{...input.plan,days:input.plan.days.map(day=>({...day,slots:day.slots.map(s=>({
      ...s,staffId:'',cohortId:'',resourceId:''}))}))}}});
  assert.equal(all.valid,true);assert.equal(all.reservedResourceDays,0);
  assert.equal(ledger(db,'staff','staff_1').bookings.length,1);
});
test('V6.42 cross-course bookings are allowed on separate dates without pretending dates conflict',async()=>{
  const db=await ready();seedResources(db);
  const first=await propose(db,{plan:resourcePlan()});await decision(db,first.requestId);
  const {input}=await addOtherCourse(db,{startOn:'2026-11-30',endOn:'2026-12-07'});
  const second=await Daily.propose({db,auth:author,input});
  await Daily.decide({db,auth:reviewer,input:{institutionId:inst,
    courseId:'course_2',weekId:'week_other',requestId:second.requestId,
    expectedRevision:1,action:'approve'}});
  assert.equal(ledger(db,'staff','staff_1','2026-11-23').bookings.length,1);
  assert.equal(ledger(db,'staff','staff_1','2026-11-30').bookings.length,1);
});
test('V6.42 committed room booking can be re-used by other course only after verified release',async()=>{
  const db=await ready();seedResources(db);
  const first=await propose(db,{plan:resourcePlan()});await decision(db,first.requestId);
  const {input}=await addOtherCourse(db);
  const second=await Daily.propose({db,auth:author,input});
  const cancelled=await propose(db,{plan:{...resourcePlan(),mode:'hidden'}});
  await decision(db,cancelled.requestId);
  await Daily.decide({db,auth:reviewer,input:{institutionId:inst,
    courseId:'course_2',weekId:'week_other',requestId:second.requestId,
    expectedRevision:1,action:'approve'}});
  assert.equal(ledger(db,'staff','staff_1').bookings.length,1);
  assert.equal(ledger(db,'staff','staff_1').bookings[0].courseId,'course_2');
});

function officialSession(db){
  seedResources(db);
  liveResource(db,'term_1','term',{
    startDate:'2026-11-01',endDate:'2026-12-31',timeZone:'Asia/Aden'});
  liveResource(db,'session_1','session',{
    termId:'term_1',cohortId:'cohort_1',staffId:'staff_1',resourceId:'room_1',
    weekday:1,startMinute:540,endMinute:600});
}
test('V6.42 an unlinked new plan cannot collide with an approved official classroom session',async()=>{
  const db=await ready();officialSession(db);
  const req=await propose(db,{plan:resourcePlan({startSecond:32400,endSecond:36000})});
  await assert.rejects(decision(db,req.requestId),/schedule_official_resource_conflict/);
  assert.equal(ledger(db,'resource','room_1'),undefined);
});
test('V6.42 exact staff/cohort/room and minute times may be linked to audited official session',async()=>{
  const db=await ready();officialSession(db);
  const linked=resourcePlan({sessionId:'session_1',startSecond:32400,endSecond:36000});
  const preview=await Daily.preview({db,auth:author,input:args(db,{plan:linked})});
  assert.equal(preview.valid,true);assert.equal(preview.officialSessionsChecked,1);
  const req=await propose(db,{plan:linked});await decision(db,req.requestId);
  assert.equal(stored(db).plan.days[0].slots[0].sessionId,'session_1');
  const clean=S.studentPlan(stored(db).plan);
  assert.equal('sessionId' in clean.days[0].slots[0],false);
});
test('V6.42 linking official session with incorrect seconds is refused',async()=>{
  const db=await ready();officialSession(db);
  const req=await propose(db,{plan:resourcePlan({sessionId:'session_1',
    startSecond:32401,endSecond:36000})});
  await assert.rejects(decision(db,req.requestId),/schedule_official_session_mismatch/);
});
test('V6.42 a holiday cancels official occurrence and blocks an artificial linked lesson',async()=>{
  const db=await ready();officialSession(db);
  liveResource(db,'holiday_1','holiday',{termId:'term_1',date:'2026-11-23'});
  const req=await propose(db,{plan:resourcePlan({sessionId:'session_1',
    startSecond:32400,endSecond:36000})});
  await assert.rejects(decision(db,req.requestId),/schedule_official_session_mismatch/);
});
test('V6.42 an independently approved moved official session is linkable only on its new date',async()=>{
  const db=await ready();officialSession(db);
  liveResource(db,'exception_1','exception',{sessionId:'session_1',date:'2026-11-23',
    newDate:'2026-11-24',action:'move',startMinute:600,endMinute:660,reason:'تعويض'});
  const schedule=resourcePlan({sessionId:'session_1',startSecond:36000,endSecond:39600});
  schedule.days[0].slots=[];
  schedule.days[1].slots=[slot('moved',{
    sessionId:'session_1',staffId:'staff_1',resourceId:'room_1',cohortId:'cohort_1',
    startSecond:36000,endSecond:39600})];
  const req=await propose(db,{plan:schedule});await decision(db,req.requestId);
  assert.equal(ledger(db,'staff','staff_1','2026-11-23'),undefined);
  assert.equal(ledger(db,'staff','staff_1','2026-11-24').bookings[0].slotId,'moved');
});
test('V6.42 forged official session audit and cross-zone binding are both rejected',async()=>{
  const db=await ready();officialSession(db);
  const linked=resourcePlan({sessionId:'session_1',startSecond:32400,endSecond:36000});
  db.docs.get(db.path('academy_department_audit/session_1_r1')).digest='bad';
  const req=await propose(db,{plan:linked});
  await assert.rejects(decision(db,req.requestId),/schedule_official_source_audit_failed/);
  liveResource(db,'session_1','session',{termId:'term_1',cohortId:'cohort_1',
    staffId:'staff_1',resourceId:'room_1',weekday:1,startMinute:540,endMinute:600});
  const next=await propose(db,{plan:{...linked,timezone:'UTC'}});
  await assert.rejects(decision(db,next.requestId),/schedule_official_timezone_mismatch/);
});
test('XLSX report is restricted to authorized staff and contains approved, not local draft, data',async()=>{
  const db=await ready();
  const proposed=await propose(db);
  await assert.rejects(Daily.report({db,input:{...args(db),format:'xlsx'},auth:reviewer}),
    /schedule_not_found/);
  await decision(db,proposed.requestId);
  const approved=await Daily.report({db,input:{...args(db),format:'xlsx'},auth:reviewer});
  assert.equal(approved.scheduleRevision,1);
  assert.match(approved.scope,/staff_schedule/);
  const file=Buffer.from(approved.xlsxBase64,'base64');
  assert.equal(file.readUInt32LE(0),0x04034b50);
  assert.ok(file.length>1000);
  await assert.rejects(Daily.report({db,input:{...args(db),format:'xlsx'},auth:student}),
    /permission_denied/);
});
