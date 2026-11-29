'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const U=require('../functions/academy_units_logic.cjs');
const T=require('../functions/academy_units_transaction.cjs');
const inst='institution_1',base=`institutions/${inst}`;
const teacher={uid:'teacher_1',token:{institutionId:inst,role:'teacher',email_verified:true}};
const admin={uid:'admin_1',token:{institutionId:inst,role:'admin',email_verified:true}};
const student={uid:'student_1',token:{institutionId:inst,role:'student',email_verified:true}};
const u=(id,seconds=3601)=>({id,title:`وحدة ${id}`,outcome:'يتقن الموضوع',durationSeconds:seconds});
function course(outline=[u('unit_1'),u('unit_2')]){return {recordId:'course_1',institutionId:inst,
  type:'course',parentId:'program_1',status:'published',revision:5,outline,
  plannedSeconds:outline.reduce((s,r)=>s+r.durationSeconds,0),title:'مقرر',
  courseCode:'COURSE1',entryRequirements:'',learningOutcomes:['فهم'],instructors:['المعلم'],
  level:'beginner',deliveryMode:'self_paced',completionPercent:80,lastEditorUid:teacher.uid};}
class DB{
  constructor(){this.docs=new Map();this.next=0;this.abort=false;this.docs.set(`${base}/academy_catalog/course_1`,course());
    // course -> program -> track -> specialization -> field; all published.
    const ancestors=[['program_1','program','track_1'],['track_1','track','discipline_1'],
      ['discipline_1','discipline','field_1'],['field_1','field',null]];
    for(const [id,type,parentId] of ancestors)this.docs.set(`${base}/academy_catalog/${id}`,
      {recordId:id,institutionId:inst,type,parentId,status:'published',revision:1});
  }
  doc(path){return {path,id:path.split("/").at(-1),collection:name=>this.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id??`auto_${++this.next}`}`),
    where:(field,op,value)=>({limit:n=>({query:true,path,field,op,value,n})})};}
  async runTransaction(fn){const pending=[];
    const tx={get:async ref=>{
      if(ref.query){const docs=[...this.docs.entries()]
        .filter(([path,row])=>path.startsWith(`${ref.path}/`)&&row[ref.field]===ref.value)
        .slice(0,ref.n).map(([path,row])=>({id:path.split('/').at(-1),data:()=>structuredClone(row)}));
        return {docs,size:docs.length};}
      const value=this.docs.get(ref.path);
      return value?{exists:true,data:()=>structuredClone(value)}:{exists:false};},
      create:(ref,value)=>pending.push(['create',ref.path,value]),
      update:(ref,value)=>pending.push(['update',ref.path,value]),
      set:(ref,value)=>pending.push(['set',ref.path,value])};
    const result=await fn(tx);
    if(this.abort)throw new Error('abort');
    for(const [kind,path] of pending)if(kind==='create'&&this.docs.has(path))throw Error('duplicate');
    for(const [kind,path,value] of pending)this.docs.set(path,
      kind==='update'?{...this.docs.get(path),...value}:value);
    return result;
  }
  getCourse(){return this.docs.get(`${base}/academy_catalog/course_1`);}
  getRequest(id){return this.docs.get(`${base}/academy_unit_change_requests/${id}`);}
  getEpoch(){return this.docs.get(`${base}/academy_course_catalog_epochs/course_1`);}
  audit(){return [...this.docs.entries()].filter(([path])=>path.includes('/academy_unit_change_audit/'));}
}
const timestamp=()=>123456789;
const input=(db,outline,reason='إعادة تنظيم الوحدات التعليمية')=>({institutionId:inst,
  courseId:'course_1',expectedCourseRevision:db.getCourse().revision,outline,reason});
const propose=(db,data,auth=teacher)=>T.proposeUnitPlan({db,input:data,auth,serverTimestamp:timestamp});
const decide=(db,id,action='approve',auth=admin,revision=1)=>T.decideUnitPlan({db,auth,
  input:{institutionId:inst,courseId:'course_1',requestId:id,action,expectedRevision:revision,
    ...(action==='reject'?{decisionReason:'تحتاج الخطة إلى تعديل'}:{})},
  serverTimestamp:timestamp});
test('unit additions, edits and ordering are proposed and approved independently',async()=>{
  const db=new DB(),outline=[u('unit_2'),u('unit_1',7001),u('unit_3',15)];
  const created=await propose(db,input(db,outline));
  assert.equal(created.status,'submitted');assert.equal(db.getCourse().outline.length,2);
  assert.equal(db.getRequest(created.requestId).status,'submitted');
  const approved=await decide(db,created.requestId);
  assert.equal(approved.status,'approved');assert.equal(approved.courseRevision,6);
  assert.deepEqual(db.getCourse().outline,outline);
  assert.equal(db.getCourse().plannedSeconds,10617);
  assert.equal(db.getEpoch().revision,1);
  assert.equal(db.audit().length,2);
});
test('student cannot propose, reviewer must not be the proposer',async()=>{
  const db=new DB();
  await assert.rejects(propose(db,input(db,[u('unit_1')]),student),/permission_denied/);
  const created=await propose(db,input(db,[u('unit_1')]));
  await assert.rejects(decide(db,created.requestId,'approve',teacher),/permission_denied/);
  const adminCreated=await propose(db,input(db,[u('unit_1')]),admin);
  await assert.rejects(decide(db,adminCreated.requestId,'approve',admin),/separation_of_duties/);
});
test('a teacher may only propose edits to a course they author',async()=>{
  const db=new DB();db.getCourse().lastEditorUid='another_teacher';
  await assert.rejects(propose(db,input(db,[u('unit_1')])),/permission_denied/);
  const request=await propose(db,input(db,[u('unit_1')]),admin);
  assert.equal(request.status,'submitted');
});
test('cannot remove any unit referenced by a draft or published lesson',async()=>{
  const db=new DB(),created=await propose(db,input(db,[u('unit_1')]));
  db.docs.set(`${base}/academy_catalog/lesson_1`,{recordId:'lesson_1',type:'lesson',
    institutionId:inst,parentId:'course_1',unitId:'unit_2',status:'draft'});
  await assert.rejects(decide(db,created.requestId),/unit_has_linked_lessons/);
  assert.equal(db.getRequest(created.requestId).status,'submitted');
  assert.equal(db.getCourse().revision,5);
});
test('Firestore field ordering cannot invalidate an untouched unit plan',async()=>{
  const db=new DB();
  const proposal=await propose(db,input(db,[u('unit_2'),u('unit_1',56)]));
  const reorder=(item)=>({durationSeconds:item.durationSeconds,outcome:item.outcome,
    title:item.title,id:item.id});
  db.getCourse().outline=db.getCourse().outline.map(reorder);
  db.getRequest(proposal.requestId).proposedOutline=
    db.getRequest(proposal.requestId).proposedOutline.map(reorder);
  assert.equal((await decide(db,proposal.requestId)).status,'approved');
});
test('stale course revisions cannot be approved after another unit plan',async()=>{
  const db=new DB();
  const first=await propose(db,input(db,[u('unit_1')]));
  const second=await propose(db,input(db,[u('unit_2')]));
  await decide(db,first.requestId);
  await assert.rejects(decide(db,second.requestId),/unit_course_changed/);
});
test('administrative rejection requires a recorded reason',async()=>{
  const db=new DB(),created=await propose(db,input(db,[u('unit_1')]));
  await assert.rejects(T.decideUnitPlan({db,auth:admin,serverTimestamp:timestamp,
    input:{institutionId:inst,courseId:'course_1',requestId:created.requestId,
      action:'reject',expectedRevision:1,decisionReason:'لا'}}),
    /unit_rejection_reason_required/);
  await decide(db,created.requestId,'reject');
  assert.equal(db.getRequest(created.requestId).decisionReason,'تحتاج الخطة إلى تعديل');
});
test('reject and cancel are audited and never mutate published course',async()=>{
  const db=new DB();
  const rejected=await propose(db,input(db,[u('unit_1')]));
  await decide(db,rejected.requestId,'reject');
  const cancelled=await propose(db,input(db,[u('unit_1')]));
  await decide(db,cancelled.requestId,'cancel',teacher);
  assert.equal(db.getCourse().revision,5);
  assert.equal(db.audit().length,4);
  assert.equal(db.getEpoch(),undefined);
});
test('request integrity rejects modified payload and replayed decision',async()=>{
  const db=new DB(),p=await propose(db,input(db,[u('unit_1')]));
  db.getRequest(p.requestId).proposedOutline[0].title='عبث';
  await assert.rejects(decide(db,p.requestId),/unit_request_integrity_failed/);
  db.getRequest(p.requestId).proposedOutline[0].title=u('unit_1').title;
  await decide(db,p.requestId);
  await assert.rejects(decide(db,p.requestId),/revision_conflict/);
});
test('transaction abort leaves no proposal, epoch, or audit changes',async()=>{
  const db=new DB();db.abort=true;
  await assert.rejects(propose(db,input(db,[u('unit_1')])),/abort/);
  assert.equal(db.audit().length,0);
  assert.equal([...db.docs.keys()].filter(k=>k.includes('change_requests')).length,0);
});
test('unit schema supports 100 but refuses 101, duplicates and oversized durations',()=>{
  assert.equal(U.normalizedOutline(course(),Array.from({length:100},(_,i)=>u(`unit_${i}`,1))).outline.length,100);
  assert.throws(()=>U.normalizedOutline(course(),Array.from({length:101},(_,i)=>u(`unit_${i}`,1))),/invalid_unit_outline|invalid_course_profile/);
  assert.throws(()=>U.normalizedOutline(course(),[u('same'),u('same')]),/invalid_course_outline/);
  assert.throws(()=>U.normalizedOutline(course(),[u('unit1',90000)]),/invalid_course_outline/);
});
test('removal is denied when linked lesson scan exceeds bound',async()=>{
  const db=new DB(),created=await propose(db,input(db,[u('unit_1')]));
  for(let i=0;i<301;i++)db.docs.set(`${base}/academy_catalog/lesson_${i}`,
    {recordId:`lesson_${i}`,type:'lesson',institutionId:inst,parentId:'course_1',unitId:'unit_1'});
  await assert.rejects(decide(db,created.requestId),/unit_lesson_index_limit/);
});
