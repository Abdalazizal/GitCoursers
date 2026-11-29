'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const W=require('../functions/academy_week_control_logic.cjs');
const T=require('../functions/academy_week_control_transaction.cjs');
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
      set:(r,row)=>actions.push(['set',r.path,row])};
    const response=await callback(tx);
    if(this.abort)throw Error('abort');
    for(const [action,path] of actions)if(action==='create'&&this.docs.has(path))throw Error('duplicate');
    for(const [action,path,row] of actions){this.put(path,action==='update'?{...this.docs.get(path),...row}:row);}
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

const timestamp=()=>123;
const plan=(id='week_1',extra={})=>({weekId:id,unitId:'unit_1',order:1,
  title:'الأسبوع الدراسي الأول',outcome:'إتقان أساسيات الوحدة',startOn:'',endOn:'',
  mode:'published',targetSeconds:900,points:20,lessonIds:['lesson_1'],...extra});
function input(db,week=plan(),reason='إنشاء الأسبوع لإدارة التدريب'){return {
  institutionId:inst,courseId:'course_1',week,reason,
  expectedCourseRevision:db.course().revision,
  expectedWeekRevision:db.week(week.weekId)?.revision||0};}
const propose=(db,week=plan(),auth=author)=>T.propose({db,input:input(db,week),auth,serverTimestamp:timestamp});
const decide=(db,id,action='approve',auth=reviewer,other={})=>T.decide({db,
  input:{institutionId:inst,courseId:'course_1',requestId:id,action,expectedRevision:1,...other},
  auth,serverTimestamp:timestamp});
test('weekly plan is proposed, approved independently, auditable, and in the staff report',async()=>{
  const db=new DB();const p=await propose(db);
  assert.equal(db.week('week_1'),undefined);
  await decide(db,p.requestId);
  assert.equal(db.week('week_1').week.title,'الأسبوع الدراسي الأول');
  assert.equal(db.week('week_1').links[0].revision,3);
  const list=await T.list({db,input:{institutionId:inst,courseId:'course_1'},auth:reviewer});
  assert.equal(list.weeks.length,1);assert.equal(list.weeks[0].lessonCount,1);
  const report=await T.report({db,input:{institutionId:inst,courseId:'course_1',weekId:'week_1'},auth:reviewer});
  assert.deepEqual(report.statistics,{linked:1,published:1,stale:0,actualLessonSeconds:100,targetSeconds:900,targetDifferenceSeconds:-800});
  assert.equal(report.lessons.length,1);
  assert.equal([...db.docs.entries()].filter(([path])=>path.includes('/academy_week_change_audit/')).length,2);
});
test('reordering, lesson mapping and content editing preserve fixed week identity',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  const edited=await propose(db,plan('week_1',{title:'الأسبوع بعد التعديل',
    order:2,lessonIds:['lesson_1','lesson_2']}));
  await decide(db,edited.requestId);
  assert.equal(db.week('week_1').revision,2);
  assert.equal(db.week('week_1').links.length,2);
  assert.equal(db.week('week_1').week.title,'الأسبوع بعد التعديل');
});
test('duplicate order, overlapping dates, and repeated lesson allocation fail closed',async()=>{
  const db=new DB(),first=await propose(db);await decide(db,first.requestId);
  const second=await propose(db,plan('week_2',{lessonIds:['lesson_2']}));
  await assert.rejects(decide(db,second.requestId),/week_plan_conflict/);
  assert.equal(db.week('week_2'),undefined);
  const third=await propose(db,plan('week_3',{order:2,lessonIds:['lesson_1']}));
  await assert.rejects(decide(db,third.requestId),/week_plan_conflict/);
  const changed=await propose(db,plan('week_1',{mode:'scheduled',startOn:'2026-11-23',endOn:'2026-11-30'}));
  await decide(db,changed.requestId);
  const overlap=await propose(db,plan('week_4',{order:3,lessonIds:['lesson_2'],
    mode:'scheduled',startOn:'2026-11-25',endOn:'2026-12-02'}));
  await assert.rejects(decide(db,overlap.requestId),/week_date_overlap/);
});
test('students may not submit, and teacher must own the course',async()=>{
  const db=new DB();await assert.rejects(propose(db,plan(),student),/permission_denied/);
  await assert.rejects(propose(db,plan(),other),/permission_denied/);
  const p=await propose(db);
  await assert.rejects(decide(db,p.requestId,'approve',author),/permission_denied/);
  await assert.rejects(decide(db,p.requestId,'approve',actor('admin_no_grant','admin')),/department_permission_denied/);
  await decide(db,p.requestId);
  await assert.rejects(decide(db,p.requestId),/revision_conflict/);
});
test('staff proposal uses optimistic revisions, protected audit, no-op protection',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  await assert.rejects(propose(db,plan()),/week_no_changes/);
  await assert.rejects(T.propose({db,input:{...input(db,plan('week_1',{title:'معدل'})),expectedWeekRevision:0},auth:author}),/revision_conflict/);
  const newer=await propose(db,plan('week_1',{title:'الأسبوع المعدل'}));
  db.request(newer.requestId).week.title='عبث';
  await assert.rejects(decide(db,newer.requestId),/week_request_integrity_failed/);
  assert.equal(db.week('week_1').revision,1);
});
test('reject and cancel require reasons and do not change approved plan',async()=>{
  const db=new DB(),p=await propose(db);
  await assert.rejects(decide(db,p.requestId,'reject',reviewer,{decisionReason:'no'}),/week_rejection_reason_required/);
  await decide(db,p.requestId,'reject',reviewer,{decisionReason:'تحتاج الخطة إلى ضبط الجلسات'});
  const second=await propose(db);
  await decide(db,second.requestId,'cancel',author);
  assert.equal(db.week('week_1'),undefined);
});
test('cannot publish a week without published lessons, or with wrong-unit links',async()=>{
  const db=new DB();db.lesson('lesson_1').status='draft';
  const p=await propose(db);await assert.rejects(decide(db,p.requestId),/week_requires_published_lesson/);
  const x=await propose(db,plan('week_2',{order:2,lessonIds:['lesson_3']}));
  await assert.rejects(decide(db,x.requestId),/week_lesson_integrity_failed/);
});
test('dates, duration, statuses, link counts and order are bounded',()=>{
  const course=new DB().course();
  assert.throws(()=>W.canonical(plan('week_x',{order:105}),course),/invalid_week_plan/);
  assert.throws(()=>W.canonical(plan('week_x',{mode:'scheduled'}),course),/invalid_week_dates/);
  assert.throws(()=>W.canonical(plan('week_x',{mode:'scheduled',startOn:'2026-02-29',endOn:'2026-03-01'}),course),/invalid_week_dates/);
  assert.throws(()=>W.canonical(plan('week_x',{mode:'scheduled',startOn:'2026-11-01',endOn:'2026-11-09'}),course),/invalid_week_dates/);
  assert.throws(()=>W.canonical(plan('week_x',{lessonIds:Array(25).fill('l')}),course),/invalid_week_plan/);
  assert.throws(()=>W.canonical(plan('week_x',{unitId:'missing'}),course),/week_unknown_unit/);
  assert.equal(W.open({week:plan('week_1',{mode:'scheduled',startOn:'2026-11-22',endOn:'2026-11-29'})},new Date('2026-11-21T23:59:00Z')),false);
  assert.equal(W.open({week:plan('week_1',{mode:'scheduled',startOn:'2026-11-22',endOn:'2026-11-29'})},new Date('2026-11-22T00:00:00Z')),true);
  assert.equal(W.open({week:plan('week_1',{mode:'scheduled',startOn:'2026-11-22',endOn:'2026-11-29'})},new Date('2026-11-29T00:00:00Z')),false);
});
test('course changes invalidate pending proposals, and aborted transactions never publish',async()=>{
  const db=new DB(),p=await propose(db);db.course().revision++;
  await assert.rejects(decide(db,p.requestId),/week_course_revision_conflict/);
  db.course().revision--;db.abort=true;
  await assert.rejects(decide(db,p.requestId),/abort/);
  assert.equal(db.week('week_1'),undefined);
});
test('student cannot open a week without independently verified admission and enrollment',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  await assert.rejects(T.student({db,input:{institutionId:inst,courseId:'course_1',cohortId:'cohort_1'},auth:student}),/program_admission_required/);
  await assert.rejects(T.detail({db,input:{institutionId:inst,courseId:'course_1',cohortId:'cohort_1',weekId:'week_1'},auth:student}),/program_admission_required/);
});
test('live changes to linked lessons are flagged as stale and do not fabricate progress',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  db.lesson('lesson_1').revision=4;
  const rep=await T.report({db,input:{institutionId:inst,courseId:'course_1',weekId:'week_1'},auth:reviewer});
  assert.equal(rep.statistics.stale,1);assert.equal(rep.statistics.published,0);
});
test('an institutional reviewer needs live department grant for reports',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  await assert.rejects(T.report({db,input:{institutionId:inst,courseId:'course_1',weekId:'week_1'},auth:actor('admin_no_grant','admin')}),/department_permission_denied/);
});
test('week prerequisite must refer to an earlier reviewed week',async()=>{
  const db=new DB();
  const p=await propose(db,plan('week_2',{order:2,lessonIds:['lesson_2'],
    requiresPreviousWeek:true,previousWeekId:'week_1'}));
  await assert.rejects(decide(db,p.requestId),/week_prerequisite_invalid/);
  const p1=await propose(db);await decide(db,p1.requestId);
  await decide(db,p.requestId);
  assert.equal(db.week('week_2').week.previousWeekId,'week_1');
});
test('archiving prerequisite week with dependent week is blocked',async()=>{
  const db=new DB();const a=await propose(db);await decide(db,a.requestId);
  const b=await propose(db,plan('week_2',{order:2,lessonIds:['lesson_2'],
    requiresPreviousWeek:true,previousWeekId:'week_1'}));await decide(db,b.requestId);
  const p=await propose(db,plan('week_1',{mode:'archived'}));
  await assert.rejects(decide(db,p.requestId),/week_plan_breaks_prerequisites/);
  assert.equal(db.week('week_1').week.mode,'published');
});
test('tampering with request reason or base revision invalidates immutable request digest',async()=>{
  const db=new DB(),p=await propose(db);
  db.request(p.requestId).reason='الطلب غير معتمد بعد العبث';
  await assert.rejects(decide(db,p.requestId),/week_request_integrity_failed/);
  db.request(p.requestId).reason='إنشاء الأسبوع لإدارة التدريب';
  db.request(p.requestId).baseCourseRevision=6;
  await assert.rejects(decide(db,p.requestId),/week_request_integrity_failed/);
});
test('tampering with an approved weekly plan or removing receipt fails closed',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  db.week('week_1').links[0].revision=999;
  await assert.rejects(T.list({db,input:{institutionId:inst,courseId:'course_1'},auth:reviewer}),/week_integrity_failed/);
  db.week('week_1').links[0].revision=3;
  db.docs.delete(db.path(`academy_course_week_receipts/${W.key('course_1','week_1')}_r1`));
  await assert.rejects(T.list({db,input:{institutionId:inst,courseId:'course_1'},auth:reviewer}),/week_receipt_integrity_failed/);
});
test('history is staff-only and includes both proposal and approval, with no student access',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  const events=await T.history({db,input:{institutionId:inst,courseId:'course_1',weekId:'week_1'},auth:reviewer});
  assert.equal(events.items.length,2);
  await assert.rejects(T.history({db,input:{institutionId:inst,courseId:'course_1',weekId:'week_1'},auth:student}),/permission_denied/);
});
test('course-wide audited weekly portfolio groups weeks by unit and exports all plan metadata',async()=>{
  const db=new DB(),a=await propose(db);await decide(db,a.requestId);
  const b=await propose(db,plan('week_2',{order:2,unitId:'unit_2',lessonIds:['lesson_3'],points:30}));
  await decide(db,b.requestId);
  const result=await T.portfolio({db,input:{institutionId:inst,courseId:'course_1',format:'csv'},auth:reviewer});
  assert.equal(result.summary.totalWeeks,2);
  assert.equal(result.summary.activeWeeks,2);
  assert.equal(result.summary.published,2);
  assert.equal(result.summary.linkedLessons,2);
  assert.equal(result.summary.uniqueLinkedLessons,2);
  assert.equal(result.summary.totalPoints,50);
  assert.equal(result.summary.byUnit.length,2);
  assert.equal(result.exportedWeeks,2);
  assert.equal(result.csv.split('\r\n').length,3);
  assert.equal(result.completeness,'all_approved_weeks_up_to_104');
  await assert.rejects(T.portfolio({db,input:{institutionId:inst,courseId:'course_1'},auth:student}),/permission_denied/);
});
test('a changed course revision is surfaced as stale metadata in portfolio, not falsely current',async()=>{
  const db=new DB(),a=await propose(db);await decide(db,a.requestId);
  db.course().revision++;
  const data=await T.portfolio({db,input:{institutionId:inst,courseId:'course_1'},auth:reviewer});
  assert.equal(data.summary.staleCourseRevision,1);
});
test('weekly CSV neutralizes formula-like titles',async()=>{
  const db=new DB(),a=await propose(db,plan('week_1',{title:'=1+1 سوء استخدام'}));
  await decide(db,a.requestId);
  const result=await T.portfolio({db,input:{institutionId:inst,courseId:'course_1',format:'csv'},auth:reviewer});
  assert.match(result.csv,/"'=1\+1 سوء استخدام"/);
});
