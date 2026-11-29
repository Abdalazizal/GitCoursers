'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const M=require('../functions/academy_unit_lesson_moves_logic.cjs');
const T=require('../functions/academy_unit_lesson_moves_transaction.cjs');
const inst='school_1',root=`institutions/${inst}`;
const teacher={uid:'teacher_1',token:{institutionId:inst,role:'teacher',email_verified:true}};
const admin={uid:'admin_1',token:{institutionId:inst,role:'admin',email_verified:true}};
const student={uid:'student_1',token:{institutionId:inst,role:'student',email_verified:true}};
const unit=id=>({id,title:id,outcome:'مسار تعليمي',durationSeconds:300});
const lesson=(id,unitId='u_1',sequence=1)=>({type:'lesson',recordId:id,institutionId:inst,
  parentId:'course_1',unitId,sequence,status:'published',revision:5,prerequisites:[],
  lastEditorUid:teacher.uid,title:'مقدمة',contentBlocks:[{kind:'text',title:'ملف',body:'تفاصيل'}],
  durationSeconds:100});
const course=()=>({type:'course',recordId:'course_1',institutionId:inst,
  parentId:'program_1',status:'published',revision:5,outline:[unit('u_1'),unit('u_2')],
  plannedSeconds:600});
class DB{
  constructor(){this.docs=new Map();this.next=0;this.abort=false;
    this.docs.set(`${root}/academy_catalog/course_1`,course());
    this.docs.set(`${root}/academy_catalog/l_1`,lesson('l_1'));
    for(const [id,type,parentId] of [['program_1','program','track_1'],
      ['track_1','track','discipline_1'],['discipline_1','discipline','field_1'],
      ['field_1','field',null]])this.docs.set(`${root}/academy_catalog/${id}`,
        {type,recordId:id,parentId,status:'published',institutionId:inst,revision:1});
  }
  doc(path){return {path,id:path.split('/').at(-1),collection:name=>this.collection(`${path}/${name}`)}}
  collection(path){return {doc:id=>this.doc(`${path}/${id??`auto_${++this.next}`}`),
    where:(field,op,value)=>({limit:n=>({query:true,path,field,op,value,n,
      get:async()=>this.query(path,field,value,n)})})};}
  query(path,field,value,n){const docs=[...this.docs.entries()].filter(([p,row])=>
    p.startsWith(`${path}/`)&&p.slice(path.length+1).indexOf('/')===-1&&row[field]===value)
    .slice(0,n).map(([p,row])=>({id:p.split('/').at(-1),data:()=>structuredClone(row)}));
    return {docs,size:docs.length};}
  async runTransaction(fn){const pending=[];const tx={
    get:async ref=>{
      if(ref.query)return this.query(ref.path,ref.field,ref.value,ref.n);
      const row=this.docs.get(ref.path);
      return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};},
    create:(r,v)=>pending.push(['create',r.path,v]),
    update:(r,v)=>pending.push(['update',r.path,v]),
    set:(r,v)=>pending.push(['set',r.path,v]),
    delete:r=>pending.push(['delete',r.path])};
    const result=await fn(tx);
    if(this.abort)throw Error('aborted');
    for(const [kind,path] of pending)if(kind==='create'&&this.docs.has(path))throw Error('duplicate');
    for(const [kind,path,value] of pending){if(kind==='delete')this.docs.delete(path);
      else this.docs.set(path,kind==='update'?{...this.docs.get(path),...value}:value);}
    return result;
  }
  getLesson(){return this.docs.get(`${root}/academy_catalog/l_1`);}
  getCourse(){return this.docs.get(`${root}/academy_catalog/course_1`);}
  getMove(id){return this.docs.get(`${root}/academy_unit_lesson_moves/${id}`);}
  audit(){return [...this.docs.keys()].filter(k=>k.includes('academy_unit_lesson_move_audit/'));}
}
const timestamp=()=>123456789;
const payload=(db,overrides={})=>({institutionId:inst,courseId:'course_1',lessonId:'l_1',
  toUnitId:'u_2',toSequence:2,expectedCourseRevision:db.getCourse().revision,
  expectedLessonRevision:db.getLesson().revision,reason:'تنظيم تسلسل الدروس بين الوحدات',
  ...overrides});
const propose=(db,data=payload(db),auth=teacher)=>
  T.propose({db,auth,input:data,serverTimestamp:timestamp});
const decide=(db,id,action='approve',auth=admin,extra={})=>
  T.decide({db,auth,input:{institutionId:inst,courseId:'course_1',requestId:id,
    expectedRevision:1,action,...(action==='reject'?{decisionReason:'ترتيب غير مناسب'}:{}),...extra},
  serverTimestamp:timestamp});
test('independently approved move preserves lesson ID and content and invalidates completion',async()=>{
  const db=new DB(),p=await propose(db);
  assert.equal(db.getLesson().unitId,'u_1');
  const moved=await decide(db,p.requestId);
  assert.equal(moved.status,'approved');assert.equal(db.getLesson().unitId,'u_2');
  assert.equal(db.getLesson().sequence,2);assert.equal(db.getLesson().revision,6);
  assert.equal(db.getCourse().revision,5);
  assert.equal(db.getLesson().contentBlocks[0].title,'ملف');
  const epoch=db.docs.get(`${root}/academy_course_catalog_epochs/course_1`);
  assert.equal(epoch.revision,1);assert.equal(db.audit().length,2);
  assert.equal(db.getMove(p.requestId).status,'approved');
  assert.equal(db.docs.get(`${root}/academy_lesson_unique_keys/${T.uniqueKey('course_1','u_2',2)}`).recordId,'l_1');
});
test('roles and review separation forbid students and self-approval',async()=>{
  const db=new DB();
  await assert.rejects(propose(db,payload(db),student),/permission_denied/);
  const p=await propose(db);
  await assert.rejects(decide(db,p.requestId,'approve',teacher),/permission_denied/);
  const own=await propose(db,payload(db),admin);
  await assert.rejects(decide(db,own.requestId,'approve',admin),/separation_of_duties/);
});
test('teachers may move only their authored lessons',async()=>{
  const db=new DB();db.getLesson().lastEditorUid='teacher_other';
  await assert.rejects(propose(db),/permission_denied/);
  assert.equal((await propose(db,payload(db),admin)).status,'submitted');
});
test('cancel and reject never move lesson and decisions are audited',async()=>{
  const db=new DB(),p=await propose(db);await decide(db,p.requestId,'reject');
  const next=await propose(db);await decide(db,next.requestId,'cancel',teacher);
  assert.equal(db.getLesson().unitId,'u_1');assert.equal(db.audit().length,4);
  assert.equal(db.docs.has(`${root}/academy_course_catalog_epochs/course_1`),false);
});
test('request changes and replayed approvals are rejected',async()=>{
  const db=new DB(),p=await propose(db);
  db.getMove(p.requestId).toUnitId='u_1';
  await assert.rejects(decide(db,p.requestId),/unit_move_integrity_failed/);
  db.getMove(p.requestId).toUnitId='u_2';
  await decide(db,p.requestId);
  await assert.rejects(decide(db,p.requestId),/revision_conflict/);
});
test('stale course and lesson versions are rejected at approval',async()=>{
  const db=new DB(),p=await propose(db);
  db.getLesson().revision=6;
  await assert.rejects(decide(db,p.requestId),/unit_move_stale/);
  db.getLesson().revision=5;db.getCourse().revision=6;
  await assert.rejects(decide(db,p.requestId),/unit_move_stale/);
});
test('invalid targets, unchanged lessons and draft courses are rejected',async()=>{
  const db=new DB();
  await assert.rejects(propose(db,payload(db,{toUnitId:'u_missing'})),/unit_not_found/);
  await assert.rejects(propose(db,payload(db,{toUnitId:'u_1',toSequence:1})),/no_unit_move/);
  await assert.rejects(propose(db,payload(db,{toSequence:101})),/invalid_unit_sequence/);
  db.getCourse().status='draft';
  await assert.rejects(propose(db),/unit_course_not_published/);
});
test('prerequisites and dependents cannot be broken by relocation',async()=>{
  const db=new DB();db.getLesson().prerequisites=['before'];
  await assert.rejects(propose(db),/unit_move_has_prerequisites/);
  db.getLesson().prerequisites=[];
  const p=await propose(db);
  db.docs.set(`${root}/academy_catalog/l_2`,{...lesson('l_2','u_1',2),prerequisites:['l_1']});
  await assert.rejects(decide(db,p.requestId),/unit_move_has_dependents/);
  assert.equal(db.getMove(p.requestId).status,'submitted');
});
test('duplicate destination sequence is rejected after approval request',async()=>{
  const db=new DB(),p=await propose(db);
  db.docs.set(`${root}/academy_catalog/l_2`,lesson('l_2','u_2',2));
  await assert.rejects(decide(db,p.requestId),/duplicate_lesson_sequence/);
  const key=T.uniqueKey('course_1','u_2',2);
  db.docs.delete(`${root}/academy_catalog/l_2`);
  db.docs.set(`${root}/academy_lesson_unique_keys/${key}`,{recordId:'l_3'});
  await assert.rejects(decide(db,p.requestId),/duplicate_lesson_sequence/);
});
test('transaction abort leaves source, request, keys and epoch unchanged',async()=>{
  const db=new DB(),p=await propose(db);
  db.abort=true;
  await assert.rejects(decide(db,p.requestId),/aborted/);
  assert.equal(db.getLesson().unitId,'u_1');
  assert.equal(db.getMove(p.requestId).status,'submitted');
  assert.equal(db.docs.has(`${root}/academy_course_catalog_epochs/course_1`),false);
});
test('list excludes another teacher requests and never includes lesson content',async()=>{
  const db=new DB();await propose(db);
  const result=await T.list({db,auth:teacher,input:{institutionId:inst,courseId:'course_1'}});
  assert.equal(result.items.length,1);
  assert.equal(result.items[0].lessonId,'l_1');
  assert.equal('contentBlocks' in result.items[0],false);
  db.getMove(result.items[0].requestId).requestedByUid='teacher_2';
  const mine=await T.list({db,auth:teacher,input:{institutionId:inst,courseId:'course_1'}});
  assert.equal(mine.items.length,0);
  await assert.rejects(T.list({db,auth:student,input:{institutionId:inst,courseId:'course_1'}}),/permission_denied/);
});
test('transfer to a hidden unit inherits its current student access gate',async()=>{
  const Access=require('../functions/academy_unit_availability_logic.cjs');
  const db=new DB();
  db.docs.set(`${root}/academy_unit_access_policies/${Access.key('course_1','u_2')}`,{
    key:Access.key('course_1','u_2'),courseId:'course_1',unitId:'u_2',
    institutionId:inst,mode:'hidden',startOn:'',endOn:'',revision:1,
    lastReviewerUid:admin.uid,sourceRequestId:'request_1',
  });
  const proposed=await propose(db);
  await decide(db,proposed.requestId);
  assert.equal(db.getLesson().unitGate.mode,'hidden');
  assert.equal(Access.isOpen(db.getLesson().unitGate),false);
});
