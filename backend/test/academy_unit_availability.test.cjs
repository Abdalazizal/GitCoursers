'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const G=require('../functions/academy_unit_availability_logic.cjs');
const T=require('../functions/academy_unit_availability_transaction.cjs');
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
  policy(unitId='unit_1'){return this.docs.get(this.path(`academy_unit_access_policies/${G.key('course_1',unitId)}`));}
  lesson(id='lesson_1'){return this.docs.get(this.path(`academy_catalog/${id}`));}
  request(id){return this.docs.get(this.path(`academy_unit_access_requests/${id}`));}
}
const stamp=()=>123;
function input(db,extra={}){return {institutionId:inst,courseId:'course_1',
  unitId:'unit_1',expectedCourseRevision:db.course().revision,
  expectedGateRevision:db.policy()?.revision||0,mode:'hidden',startOn:'',endOn:'',
  reason:'إخفاء الوحدة لمراجعة محتواها',...extra};}
const propose=(db,payload=input(db),auth=author)=>T.propose({db,input:payload,auth,serverTimestamp:stamp});
const decide=(db,requestId,action='approve',auth=reviewer,more={})=>T.decide({db,
  input:{institutionId:inst,courseId:'course_1',requestId,action,
    expectedRevision:1,...more},auth,serverTimestamp:stamp});
test('UTC dates are strict; start inclusive and end exclusive',()=>{
  assert.throws(()=>G.profile({mode:'scheduled',startOn:'2026-02-29',endOn:'2026-03-02'}),/invalid_unit_date/);
  assert.throws(()=>G.profile({mode:'scheduled',startOn:'2026-11-25',endOn:'2026-11-25'}),/invalid_unit_window/);
  assert.throws(()=>G.profile({mode:'scheduled',startOn:'2026-01-01',endOn:'2028-01-01'}),/invalid_unit_window/);
  const gate=G.gateSnapshot({mode:'scheduled',startOn:'2026-11-22',endOn:'2026-11-24'});
  assert.equal(G.isOpen(gate,new Date('2026-11-21T23:59:59Z')),false);
  assert.equal(G.isOpen(gate,new Date('2026-11-22T00:00:00Z')),true);
  assert.equal(G.isOpen(gate,new Date('2026-11-23T23:59:59Z')),true);
  assert.equal(G.isOpen(gate,new Date('2026-11-24T00:00:00Z')),false);
  assert.throws(()=>G.assertOpen({unitGate:{mode:'hidden'}}),/unit_not_available/);
  assert.equal(G.isOpen(undefined),true);
});
test('approved hidden policy updates course authority atomically without lesson fan-out',async()=>{
  const db=new DB(),created=await propose(db);
  assert.equal(db.policy(),undefined);
  assert.equal(db.lesson().unitGate,undefined);
  const result=await decide(db,created.requestId);
  assert.equal(result.impactedLessonCount,null);
  assert.equal(result.propagation,'course_policy_atomic');
  assert.equal(db.policy().mode,'hidden');
  assert.equal(db.course().revision,6);
  assert.equal(G.effectiveGate(db.lesson(),db.course()).mode,'hidden');
  assert.equal(G.effectiveGate(db.lesson('lesson_2'),db.course()).mode,'hidden');
  assert.equal(db.lesson('lesson_3').unitGate,undefined);
  assert.equal(db.lesson().revision,3);
  assert.equal(db.docs.get(db.path('academy_course_catalog_epochs/course_1')).revision,1);
  await assert.rejects(decide(db,created.requestId),/revision_conflict/);
});
test('scheduled release inherits UTC timestamps and hides until its start',async()=>{
  const db=new DB();const p=await propose(db,input(db,{mode:'scheduled',startOn:'2026-11-22',endOn:'2026-11-30'}));
  await decide(db,p.requestId);
  assert.equal(G.isOpen(G.effectiveGate(db.lesson(),db.course()),new Date('2026-11-21T20:00:00Z')),false);
  assert.equal(G.isOpen(G.effectiveGate(db.lesson(),db.course()),new Date('2026-11-22T00:00:00Z')),true);
});
test('proposer and approver are independent with a real department approval grant',async()=>{
  const db=new DB();
  await assert.rejects(propose(db,input(db),student),/permission_denied/);
  await assert.rejects(propose(db,input(db),other),/permission_denied/);
  const created=await propose(db);
  await assert.rejects(decide(db,created.requestId,'approve',author),/permission_denied/);
  const bad=actor('admin_no_grant','admin');
  await assert.rejects(decide(db,created.requestId,'approve',bad),/department_permission_denied/);
  await decide(db,created.requestId);
  const owner=await T.list({db,input:{institutionId:inst,courseId:'course_1'},auth:author});
  assert.equal(owner.policies[0].mode,'hidden');
});
test('stale proposals fail without writes, cannot erase a policy revision',async()=>{
  const db=new DB(),first=await propose(db),second=await propose(db);
  await decide(db,first.requestId);
  const before=db.lesson().revision;
  await assert.rejects(decide(db,second.requestId),/unit_gate_stale/);
  assert.equal(db.lesson().revision,before);
  assert.equal(db.request(second.requestId).status,'submitted');
  await assert.rejects(propose(db,input(db,{expectedGateRevision:0,mode:'open'})),/revision_conflict/);
});
test('tampering with reason or dates invalidates the immutable proposal digest',async()=>{
  const db=new DB(),request=await propose(db);
  db.request(request.requestId).reason='عبث بالنص بعد تسجيل الطلب';
  await assert.rejects(decide(db,request.requestId),/unit_gate_request_integrity_failed/);
  assert.equal(db.policy(),undefined);
});
test('reject and cancel preserve existing lesson visibility and record decision',async()=>{
  const db=new DB(),first=await propose(db);
  await assert.rejects(decide(db,first.requestId,'reject',reviewer,{decisionReason:'قصير'}),/unit_gate_rejection_reason_required/);
  await decide(db,first.requestId,'reject',reviewer,{decisionReason:'المحتوى لا يحتاج إلى إخفاء الآن'});
  assert.equal(db.lesson().revision,3);
  const second=await propose(db);
  await decide(db,second.requestId,'cancel',author);
  assert.equal(db.policy(),undefined);
});
test('student lesson directory fails closed without real cohort admission and registration',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId);
  await assert.rejects(T.studentDirectory({db,input:{institutionId:inst,courseId:'course_1'},
    auth:student}),/invalid_identifier/);
  await assert.rejects(T.studentDirectory({db,input:{institutionId:inst,courseId:'course_1',
    cohortId:'cohort_1'},auth:student}),/program_admission_required/);
  await assert.rejects(T.studentDirectory({db,input:{institutionId:inst,courseId:'course_1',
    cohortId:'cohort_1'},auth:reviewer}),/permission_denied/);
});
test('aborted transaction leaves visibility, audit and revisions untouched',async()=>{
  const db=new DB(),p=await propose(db);db.abort=true;
  await assert.rejects(decide(db,p.requestId),/abort/);
  assert.equal(db.lesson().revision,3);assert.equal(db.policy(),undefined);
  assert.equal(db.request(p.requestId).status,'submitted');
});
test('no-op proposals and invalid units fail closed',async()=>{
  const db=new DB();
  await assert.rejects(propose(db,input(db,{mode:'open'})),/unit_gate_unchanged/);
  await assert.rejects(propose(db,input(db,{unitId:'missing'})),/unit_course_unavailable/);
  await assert.rejects(propose(db,input(db,{expectedCourseRevision:4})),/revision_conflict/);
});

test('course authority scales beyond 300 sibling lessons without partial writes',async()=>{
  const db=new DB();
  for(let n=0;n<451;n++)db.put(db.path(`academy_catalog/lesson_extra_${n}`),
    {...db.lesson(),recordId:`lesson_extra_${n}`,unitId:'unit_1'});
  const before=db.lesson().revision;
  const request=await propose(db);
  await decide(db,request.requestId);
  assert.equal(db.course().unitAccess.unit_1.mode,'hidden');
  assert.equal(db.lesson().revision,before);
  assert.equal(G.isOpen(G.effectiveGate(db.lesson(),db.course())),false);
  assert.equal(G.isOpen(G.effectiveGate(db.lesson('lesson_3'),db.course())),true);
});
test('reviewed prerequisite and private title remain bound to proposal digest',async()=>{
  const db=new DB();
  await assert.rejects(propose(db,input(db,{requiresPrevious:true})),/invalid_unit_requirement/);
  const accepted=await propose(db,input(db,{unitId:'unit_2',requiresPrevious:true,
    hideTitle:true}));
  await decide(db,accepted.requestId);
  assert.equal(db.course().outlinePrivacy,'restricted');
  const gate=db.course().unitAccess.unit_2;
  assert.equal(gate.previousUnitId,'unit_1');
  assert.equal(gate.requiresPrevious,true);
  assert.equal(gate.hideTitle,true);
  assert.equal(G.previousUnitId({unitId:'unit_2'},db.course()),'unit_1');
  const change=await propose(db,input(db,{unitId:'unit_2',
    expectedCourseRevision:6,expectedGateRevision:1,mode:'open',
    requiresPrevious:false,hideTitle:false}));
  db.request(change.requestId).hideTitle=true;
  await assert.rejects(decide(db,change.requestId),/unit_gate_request_integrity_failed/);
});
test('previous-unit unlock requires current enrolment-specific approved lesson receipts',async()=>{
  const Prereq=require('../functions/academy_unit_prerequisites.cjs');
  const H=require('../functions/academy_lesson_completion_logic.cjs');
  const L=require('../functions/academy_training_assignments_logic.cjs');
  const db=new DB(),course=db.course(),proof={enrollmentRecordId:'enroll_1'};
  course.unitAccess={unit_2:{mode:'open',requiresPrevious:true,previousUnitId:'unit_1'}};
  const run=()=>db.runTransaction(tx=>Prereq.unitIsUnlocked(tx,db.doc(base),
    course,'unit_2',student.uid,'cohort_1',proof));
  assert.equal(await run(),false);
  for(const lessonId of ['lesson_1','lesson_2']){
    const lesson=db.lesson(lessonId),id=H.entryId('lesson','course_1',lessonId,'cohort_1',
      proof.enrollmentRecordId,student.uid);
    const row={recordId:id,kind:'lesson',institutionId:inst,courseId:'course_1',
      lessonId,studentUid:student.uid,cohortId:'cohort_1',
      enrollmentRecordId:proof.enrollmentRecordId,lessonRevision:lesson.revision,
      courseRevision:course.revision,status:'approved',revision:3};
    db.put(db.path(`academy_lesson_completions/${id}`),row);
    db.put(db.path(`academy_lesson_completion_audit/${id}_r3`),{
      recordId:id,revision:3,digest:L.digest(row)});
  }
  assert.equal(await run(),true);
  db.lesson('lesson_1').revision++;
  assert.equal(await run(),false);
});
test('public course listing redacts unit titles and descriptions only under reviewed privacy',async()=>{
  const Public=require('../functions/academy_unit_public_courses.cjs');
  const db=new DB(),c=db.course();
  c.unitAccess={unit_2:{mode:'hidden',hideTitle:true}};
  c.description='وصف يحتوي معلومات خاصة';
  const res=await Public.listPublicCourses({db,
    input:{institutionId:inst,programId:'program_1'},auth:student});
  assert.equal(res.items.length,1);
  assert.equal(res.items[0].outline[0].title,'الأولى');
  assert.equal(res.items[0].outline[1].title,'وحدة غير معلنة');
  assert.equal(res.items[0].outline[1].outcome,'تفاصيل هذه الوحدة غير منشورة');
  assert.equal(res.items[0].description.includes('خاصة'),false);
  await assert.rejects(Public.listPublicCourses({db,
    input:{institutionId:inst,programId:'program_1'},auth:reviewer}),/permission_denied/);
});
test('unit report rejects unauthorized roles and invalid status before any data leak',async()=>{
  const Reports=require('../functions/academy_unit_reports.cjs');
  const db=new DB();
  await assert.rejects(Reports.runUnitReport({db,auth:student,input:{institutionId:inst,
    courseId:'course_1',unitId:'unit_1',cohortId:'cohort_1'}}),/permission_denied/);
  await assert.rejects(Reports.runUnitReport({db,auth:reviewer,input:{institutionId:inst,
    courseId:'course_1',unitId:'unit_1',cohortId:'cohort_1',status:'grade'}}),/invalid_unit_report_status/);
});
test('student asset signed links never issued without an independently approved enrolment',async()=>{
  const A=require('../functions/academy_unit_secure_assets.cjs');
  const db=new DB();let signs=0;
  const storage={bucket:()=>({file:()=>({getMetadata:async()=>{signs++;return [{}];}})})};
  await assert.rejects(A.studentAssets({db,storage,auth:student,input:{action:'download',
    institutionId:inst,lessonId:'lesson_1',cohortId:'cohort_1',
    assetId:'a_0123456789ABCDEFGHIJKL'}}),/program_admission_required/);
  assert.equal(signs,0);
});
