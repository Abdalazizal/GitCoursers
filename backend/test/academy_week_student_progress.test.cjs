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
const inst='academy_inst',base=`institutions/${inst}`;
const author={uid:'teacher_1',token:{institutionId:inst,role:'teacher',email_verified:true}};
const admin={uid:'admin_1',token:{institutionId:inst,role:'admin',email_verified:true}};
const student={uid:'student_1',token:{institutionId:inst,role:'student',email_verified:true}};
const Department=require('../functions/academy_department_enterprise_transaction.cjs');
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
const week=(id,unitId,order,lessonIds,previous='')=>({weekId:id,unitId,order,
  title:`الأسبوع التعليمي ${order}`,outcome:'تطبيق عملي',mode:'published',
  startOn:'',endOn:'',targetSeconds:3600,points:10,lessonIds,
  requiresPreviousWeek:!!previous,previousWeekId:previous});
async function setup(){const db=new DB();
  for(const w of [week('week_1','unit_1',1,['lesson_1']),
    week('week_2','unit_2',2,['lesson_2'],'week_1')]){
    const p=await R.propose({db,auth:author,input:{institutionId:inst,courseId:'course_1',
      week:w,expectedCourseRevision:5,expectedWeekRevision:0,
      reason:'الخطة التعليمية لأسبوع الدورة'}});
    await R.decide({db,auth:admin,input:{institutionId:inst,courseId:'course_1',
      requestId:p.requestId,action:'approve',expectedRevision:1}});
  }
  return db;
}
const input=(weekId)=>({institutionId:inst,courseId:'course_1',cohortId:'cohort_1',weekId});
test('weekly course directory shows admissible student weeks without claiming lesson unlock',async()=>{
  const db=await setup();
  const result=await R.student({db,auth:student,input:input('week_2')});
  assert.equal(result.weeks.length,2);
  assert.equal(result.weeks[1].requiresPreviousWeek,true);
  assert.equal(result.scope,'enrolled_visible_week_planner_only');
});
test('approved prior-week lessons are required before accessing dependent week details',async()=>{
  const db=await setup();
  await assert.rejects(R.detail({db,auth:student,input:input('week_2')}),/week_prerequisite_required/);
  db.approveLesson('lesson_1');
  const response=await R.detail({db,auth:student,input:input('week_2')});
  assert.equal(response.progress.publishedLessons,1);
  assert.equal(response.progress.approvedLessons,0);
  db.approveLesson('lesson_2');
  const completed=await R.detail({db,auth:student,input:input('week_2')});
  assert.equal(completed.progress.percentage,100);
  assert.equal(completed.lessons[0].completion,'approved_internal_completion');
});
test('a rejected prior-week lesson or tampered receipt never unlocks the next week',async()=>{
  const db=await setup();const id=db.approveLesson('lesson_1','rejected');
  await assert.rejects(R.detail({db,auth:student,input:input('week_2')}),/week_prerequisite_required/);
  db.docs.get(`${base}/academy_lesson_completions/${id}`).status='approved';
  await assert.rejects(R.detail({db,auth:student,input:input('week_2')}),/completion_audit_integrity_failed/);
});
test('changing a previously approved lesson revision invalidates the week prerequisite',async()=>{
  const db=await setup();db.approveLesson('lesson_1');
  db.docs.get(`${base}/academy_catalog/lesson_1`).revision=4;
  await assert.rejects(R.detail({db,auth:student,input:input('week_2')}),/week_prerequisite_stale/);
});
