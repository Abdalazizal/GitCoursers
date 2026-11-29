'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const Q=require('../functions/academy_practice_quizzes_logic.cjs');
const {runLearningActivity}=require('../functions/academy_learning_activity_transaction.cjs');
const {runPracticeQuiz}=require('../functions/academy_practice_quizzes_transaction.cjs');
const {runTraining}=require('../functions/academy_training_assignments_transaction.cjs');
const {buildActivity}=require('../functions/academy_learning_activity_logic.cjs');
const {runCourseProgress}=require('../functions/academy_course_progress_transaction.cjs');
const {PAGE,SCOPE,pageResponse}=require('../functions/academy_course_progress_logic.cjs');
const L=require('../functions/academy_training_assignments_logic.cjs');
const P=require('../functions/academy_program_admissions_logic.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const I='school_01',root=`institutions/${I}`;
const task='qz_0123456789ABCDEFGHIJKL';
const actor=(uid,role)=>({uid,token:{institutionId:I,role,email_verified:true}});
const teacher=actor('teacher_01','teacher'),admin=actor('admin_01','admin'),
  student=actor('student_01','student'),other=actor('other_01','student'),
  teacher2=actor('teacher_02','teacher'),admin2=actor('admin_02','admin');
class Query {
  constructor(path,filters=[],cursor=null,n=null,order="__name__"){this.query=true;this.path=path;
    this.filters=filters;this.cursor=cursor;this.n=n;this.order=order;}
  where(field,operator,value){return new Query(this.path,[...this.filters,{field,operator,value}],this.cursor,this.n,this.order);}
  orderBy(field){if(!['__name__','walletRevision'].includes(field))throw new Error('unsupported_test_order');return new Query(this.path,this.filters,this.cursor,this.n,field);}
  startAfter(cursor){return new Query(this.path,this.filters,cursor,this.n,this.order);}
  limit(n){return new Query(this.path,this.filters,this.cursor,n,this.order);}
}
class DB {
  constructor(){this.docs=new Map();this.counter=0;this.abort=false;this.queue=Promise.resolve();}
  doc(path){return {path,id:path.split('/').at(-1),collection:name=>this.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id||`auto_${++this.counter}`}`),
    where:(field,op,value)=>new Query(path).where(field,op,value),orderBy:field=>new Query(path).orderBy(field),limit:n=>new Query(path).limit(n)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  get(path){return this.docs.get(path);}
  async runTransaction(cb){
    const run=this.queue.then(async()=>{
      const writes=[];
      const tx={get:async ref=>{
        if(ref.query){const items=[...this.docs.entries()].filter(([path,row])=>
          path.startsWith(ref.path+'/')&&!path.slice(ref.path.length+1).includes('/')&&
          ref.filters.every(f=>f.operator==='=='&&row[f.field]===f.value)&&
          (ref.order==='__name__'||Number.isSafeInteger(row[ref.order]))&&
          (ref.cursor===null||(ref.order==='__name__'?path.split('/').at(-1):row[ref.order])>ref.cursor))
          .sort((a,b)=>ref.order==='__name__'?a[0].localeCompare(b[0]):a[1][ref.order]-b[1][ref.order]||a[0].localeCompare(b[0])).slice(0,ref.n);
          return {size:items.length,docs:items.map(([path,row])=>({id:path.split('/').at(-1),
            data:()=>structuredClone(row)}))};}
        const row=this.docs.get(ref.path);
        return row?{exists:true,data:()=>structuredClone(row)}:{exists:false};
      },create:(ref,row)=>writes.push(['create',ref.path,row]),
        set:(ref,row)=>writes.push(['set',ref.path,row])};
      const result=await cb(tx);
      if(this.abort)throw new Error('transaction_aborted');
      for(const [kind,path] of writes)if(kind==='create'&&this.docs.has(path))
        throw new Error('create_conflict');
      for(const [_,path,row] of writes)this.put(path,row);
      return result;
    });
    this.queue=run.catch(()=>{});return run;
  }
}
function fixture(){
  const db=new DB();
  const common={institutionId:I,status:'published',revision:3};
  for(const [id,type,parentId,more] of [
    ['field_1','field',null,{}],
    ['dept_1','department','field_1',{}],
    ['spec_1','discipline','field_1',{departmentId:'dept_1'}],
    ['track_1','track','spec_1',{}],
    ['program_1','program','track_1',{}],
    ['course_1','course','program_1',{outline:[{id:'unit_1'}]}],
    ['lesson_1','lesson','course_1',{unitId:'unit_1',lastEditorUid:'teacher_01'}],
  ])db.put(`${root}/academy_catalog/${id}`,
    {...common,recordId:id,type,parentId,...more});
  for(const uid of ['admin_01','admin_02'])db.put(
    `${root}/academy_department_access/${T.accessKey('dept_1',uid)}`,
    {departmentId:'dept_1',userUid:uid,active:true,rights:['view','approve']});
  const admission={institutionId:I,programId:'program_1',studentUid:student.uid,
    status:'admitted',revision:2,requestedOn:'2026-11-10',lastActorUid:'admin_01',lastReason:null};
  db.put(`${root}/academy_program_admissions/program_1/applications/${student.uid}`,admission);
  db.put(`${root}/academy_program_admissions/program_1/audit/${student.uid}_r2`,
    {revision:2,digest:P.digest(admission)});
  const record=(id,type,current)=>({schemaVersion:1,institutionId:I,departmentId:'dept_1',
    recordId:id,type,revision:3,workflowStatus:'approved',current:{...current,active:true}});
  for(const item of [
    record('term_1','term',{startDate:'2026-09-01',endDate:'2027-02-28'}),
    record('cohort_1','cohort',{title:'المستوى الأول',termId:'term_1',specializationId:'spec_1',
      trackId:'track_1',capacityStudents:20}),
    record('enroll_1','enrollment',{studentUid:student.uid,cohortId:'cohort_1',
      enrolledOn:'2026-11-10',sourceReference:'approved-independent-registrar'}),
  ]){
    db.put(`${root}/academy_department_records/${item.recordId}`,item);
    db.put(`${root}/academy_department_audit/${item.recordId}_r3`,
      {institutionId:I,departmentId:'dept_1',recordId:item.recordId,
        revision:item.revision,digest:D.digestState(item)});
  }
  db.put(`${root}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1',student.uid)}`,
    {institutionId:I,departmentId:'dept_1',cohortId:'cohort_1',studentUid:student.uid,
      recordId:'enroll_1',active:true});
  const call=(uid,action,data={},day='2026-11-20')=>runPracticeQuiz({db,auth:uid,
    input:{institutionId:I,action,...data},
    now:()=>new Date(`${day}T12:00:00Z`),serverTimestamp:()=>'<now>'});
  const recordPath=`${root}/academy_training_assignments/${task}`;
  const submissionPath=`${root}/academy_training_submissions/${Q.attemptId(task,student.uid)}`;
  return {db,call,recordPath,submissionPath};
}


const lessonId='lesson_1';
const quizId='qz_0123456789ABCDEFGHIJKL';
const assignmentId='hw_ABCDEFGHIJKLMNOPQRSTUV';
const questions=[
  {prompt:'ما العاصمة الرسمية لليمن؟',options:['صنعاء','عدن'],correctIndex:0},
  {prompt:'كم عدد الكواكب؟',options:['سبعة','ثمانية'],correctIndex:1},
];
const activity=(fixture,person=student,extra={})=>runLearningActivity({db:fixture.db,
  auth:person,input:{institutionId:I,action:'lesson',lessonId,
    cohortId:'cohort_1',...extra}});
const training=(fixture,actor,action,extra={})=>runTraining({db:fixture.db,
  auth:actor,input:{institutionId:I,action,...extra},serverTimestamp:()=>'<now>'});
const quiz=(fixture,actor,action,extra={})=>fixture.call(actor,action,extra);
async function publish(f){
  await training(f,teacher,'save',{lessonId,assignmentId,title:'مهمة مفاهيم الدرس',
    instructions:'اكتب شرحًا واضحًا لهذا الدرس التدريبي',dueOn:'',
    maxAttempts:2,expectedRevision:0});
  await training(f,teacher,'submit',{assignmentId,expectedRevision:1});
  await training(f,admin,'approve',{assignmentId,expectedRevision:2});
  await quiz(f,teacher,'save',{quizId,lessonId,title:'تقييم مفاهيم الدرس',
    description:'تقييم تكويني',maxAttempts:2,dueOn:'',questions,expectedRevision:0});
  await quiz(f,teacher,'submit',{quizId,expectedRevision:1});
  await quiz(f,admin,'approve',{quizId,expectedRevision:2});
}


function ready(){
  const f=fixture();
  Object.assign(f.db.get(`${root}/academy_catalog/lesson_1`),{
    title:'مفاهيم الدورة الأساسية',sequence:1,durationSeconds:45});
  Object.assign(f.db.get(`${root}/academy_catalog/course_1`),{
    title:'المسار التدريبي',lastEditorUid:teacher.uid});
  return f;
}
const course=(f,who=student,extra={})=>runCourseProgress({db:f.db,auth:who,
  input:{institutionId:I,action:'page',mode:'student',courseId:'course_1',
    cohortId:'cohort_1',...extra}});
function addLesson(f,id,seq){
  const base=f.db.get(`${root}/academy_catalog/lesson_1`);
  f.db.put(`${root}/academy_catalog/${id}`,{...base,recordId:id,
    title:`الدرس المنشور رقم ${seq}`,sequence:seq});
}
test('course overview is private and empty activities do not imply completion',async()=>{
  const f=ready();const report=await course(f);
  assert.equal(report.scope,SCOPE);
  assert.equal(report.mode,'student');
  assert.equal(report.pageCount,1);
  assert.equal(report.hasMore,false);
  assert.equal(report.nextCursor,null);
  assert.equal(report.pageMetrics.publishedActivities,0);
  assert.equal(report.pageMetrics.lessonsAllActivitiesParticipated,0);
  assert.equal(report.lessons[0].metrics.participationPercent,null);
  assert.deepEqual(report.recognition,{scope:'private_formative_loaded_page_only',points:0,badges:[]});
  assert.equal('completionRate' in report.pageMetrics,false);
  assert.doesNotMatch(JSON.stringify(report),/officialGrade|certificateId|answerText|correctIndex/);
});
test('three published lessons are returned in bounded, nonoverlapping pages',async()=>{
  const f=ready();addLesson(f,'lesson_2',2);addLesson(f,'lesson_3',3);
  const first=await course(f);
  assert.equal(first.pageSize,PAGE);
  assert.deepEqual(first.lessons.map(x=>x.lessonId),['lesson_1','lesson_2']);
  assert.equal(first.hasMore,true);
  assert.equal(first.nextCursor,'lesson_2');
  const second=await course(f,student,{cursor:first.nextCursor});
  assert.deepEqual(second.lessons.map(x=>x.lessonId),['lesson_3']);
  assert.equal(second.hasMore,false);
  assert.equal(second.nextCursor,null);
});
test('only audited student formative evidence is counted and no answers leak',async()=>{
  const f=ready();await publish(f);
  await training(f,student,'answer',{assignmentId,cohortId:'cohort_1',
    answerText:'هذا شرح مفصل للتدريب',expectedAssignmentRevision:3,expectedRevision:0});
  await quiz(f,student,'attempt',{quizId,cohortId:'cohort_1',
    expectedQuizRevision:3,expectedRevision:0,choices:[0,0]});
  const result=await course(f);
  assert.equal(result.pageMetrics.publishedAssignments,1);
  assert.equal(result.pageMetrics.publishedQuizzes,1);
  assert.equal(result.pageMetrics.participatedActivities,2);
  assert.equal(result.recognition.points,20);
  assert.deepEqual(result.recognition.badges,['first_participation','all_activities_in_a_lesson','all_loaded_activities']);
  assert.equal(result.pageMetrics.lessonsAllActivitiesParticipated,1);
  assert.equal(result.pageMetrics.practiceBestPercentageSum,50);
  assert.equal(result.pageMetrics.practiceBestPercentageCount,1);
  assert.equal(result.lessons[0].metrics.averageBestPracticePercent,50);
  assert.doesNotMatch(JSON.stringify(result),/answerText|correctIndex|choices|studentUid/);
});
test('teacher report is published-workload only, and staff never receive student activity',async()=>{
  const f=ready();await publish(f);
  const result=await course(f,teacher,{mode:'staff',cohortId:undefined});
  assert.equal(result.mode,'staff');
  assert.equal('recognition' in result,false);
  assert.equal(result.cohortId,null);
  assert.deepEqual(result.lessons[0].metrics,{
    publishedAssignments:1,publishedQuizzes:1,totalPublishedActivities:2});
  assert.equal(result.lessons[0].scope,'staff_published_workload_only');
  assert.deepEqual(result.lessons[0].nextSteps,[]);
  assert.equal(result.pageMetrics.participatedActivities,0);
  assert.doesNotMatch(JSON.stringify(result),/answerText|studentUid|bestPercentage|attempts/);
  const adminView=await course(f,admin,{mode:'staff',cohortId:undefined});
  assert.equal(adminView.mode,'staff');
  await assert.rejects(course(f,teacher2,{mode:'staff',cohortId:undefined}),/permission_denied/);
});
test('bad credentials, admission and enrollment are denied; no staff role can masquerade as student',async()=>{
  const f=ready();
  await assert.rejects(course(f,other),/program_admission_required/);
  await assert.rejects(course(f,teacher),/permission_denied/);
  await assert.rejects(course(f,student,{mode:'staff'}),/permission_denied/);
  await assert.rejects(course(f,student,{cohortId:'missing_cohort'}),/active_course_enrollment_required/);
  await assert.rejects(course(f,student,{action:'write'}),/invalid_course_progress_request/);
  await assert.rejects(course(f,student,{cursor:'bad/id'}),/invalid_training_identifier/);
});
test('course ancestry, lesson unit and damaged activity audits fail closed',async()=>{
  const f=ready();await publish(f);
  f.db.get(`${root}/academy_catalog/lesson_1`).unitId='wrong_unit';
  await assert.rejects(course(f),/course_lesson_integrity_failed/);
  f.db.get(`${root}/academy_catalog/lesson_1`).unitId='unit_1';
  f.db.get(`${root}/academy_training_assignments/${assignmentId}`).title='tampered';
  await assert.rejects(course(f),/training_audit_integrity_failed/);
  const g=ready();g.db.get(`${root}/academy_catalog/course_1`).status='draft';
  await assert.rejects(course(g),/course_ancestor_not_published/);
});
test('independent page summaries reject forged pagination and do not claim full course',()=>{
  const courseRow={recordId:'course_1',title:'دورة'};
  assert.throws(()=>pageResponse({course:courseRow,lessons:[],hasMore:true,
    nextCursor:'',mode:'student',cohortId:'cohort_1'}),/course_page_integrity_failed/);
  assert.doesNotThrow(()=>pageResponse({course:courseRow,lessons:[],hasMore:true,
    nextCursor:'hidden_lesson_cursor',mode:'student',cohortId:'cohort_1'}));
  assert.throws(()=>pageResponse({course:courseRow,lessons:[{lessonId:'1'}],hasMore:false,
    nextCursor:'1',mode:'student',cohortId:'cohort_1'}),/course_page_integrity_failed/);
});

test('opt-in configured recognition uses audited activity and keeps legacy contract separate',async()=>{
 const f=ready();await publish(f);
 await quiz(f,student,'attempt',{quizId,cohortId:'cohort_1',expectedQuizRevision:3,expectedRevision:0,choices:[0,0]});
 const {DEFAULT}=require('../functions/academy_foundation_policy.cjs');
 f.db.put('foundation_policies/participation_operations',{...DEFAULT,revision:2,pointsPerActivity:50,pointsPerLevel:25,firstBadge:false,updatedBy:'root1'});
 const r=await course(f,student,{recognitionPolicyVersion:1});
 assert.deepEqual(r.configuredRecognition,{points:50,level:3,pointsToNext:25,badges:[]});
 assert.equal(r.recognition.points,10);assert.equal(r.recognitionPolicy.revision,2);
 assert.equal('updatedBy' in r.recognitionPolicy,false);assert.equal('staleMinutes' in r.recognitionPolicy,false);
 const old=await course(f);assert.equal('configuredRecognition' in old,false);
 const staff=await course(f,teacher,{mode:'staff',cohortId:undefined,recognitionPolicyVersion:1});assert.equal('recognitionPolicy' in staff,false);
});

const Backfill161=require('../functions/academy_wallet_backfill.cjs');
const W161=require('../functions/academy_participation_wallet.cjs');
const BArgs=(f,patch={})=>({db:f.db,auth:student,input:{institutionId:I,courseId:'course_1',cohortId:'cohort_1',lessonId,action:'preview',previewDigest:null,...patch},timestamp:()=>'<now>'});
async function oldParticipation(){const f=ready();await publish(f);await training(f,student,'answer',{assignmentId,cohortId:'cohort_1',answerText:'هذا شرح مفصل للتدريب',expectedAssignmentRevision:3,expectedRevision:0});await quiz(f,student,'attempt',{quizId,cohortId:'cohort_1',expectedQuizRevision:3,expectedRevision:0,choices:[0,0]});const profile=W161.refs(f.db.collection('institutions').doc(I),student.uid).profile.path;for(const path of [...f.db.docs.keys()])if(path===profile||path.startsWith(profile+'/'))f.db.docs.delete(path);return {f,profile};}
test('v6161 historical audited participation preview and atomic claim across both kinds',async()=>{const {f,profile}=await oldParticipation();const p=await Backfill161.run(BArgs(f));assert.equal(p.eligible,2);assert.equal(p.points,20);assert.equal(f.db.get(profile),undefined);const r=await Backfill161.run(BArgs(f,{action:'claim',previewDigest:p.previewDigest}));assert.equal(r.claimed,2);assert.equal(f.db.get(profile).points,20);assert.equal(f.db.get(profile).revision,2);const events=[...f.db.docs].filter(([k])=>k.startsWith(profile+'/events/')).map(([,v])=>v);assert.deepEqual(events.map(e=>e.walletRevision),[1,2]);assert.ok(events.every(e=>e.origin==='verified_backfill'));assert.equal((await Backfill161.run(BArgs(f))).already,2);});
test('v6161 concurrent claims reject stale preview and do not double count',async()=>{const {f,profile}=await oldParticipation();const p=await Backfill161.run(BArgs(f));const args=BArgs(f,{action:'claim',previewDigest:p.previewDigest});const r=await Promise.allSettled([Backfill161.run(args),Backfill161.run(args)]);assert.equal(r.filter(x=>x.status==='fulfilled').length,1);assert.match(r.find(x=>x.status==='rejected').reason.message,/conflict/);assert.equal(f.db.get(profile).points,20);});
test('v6161 wrong institution, role, course, and nonmember reject historical claim',async()=>{const {f}=await oldParticipation();for(const args of [{...BArgs(f),auth:teacher},{...BArgs(f),auth:other},BArgs(f,{institutionId:'school_02'}),BArgs(f,{courseId:'wrong_course'})])await assert.rejects(Backfill161.run(args));});
test('v6161 damaged source receipt rejects migration before writes',async()=>{const {f,profile}=await oldParticipation();const key=[...f.db.docs.keys()].find(k=>k.includes('/academy_training_submission_audit/'));f.db.docs.delete(key);await assert.rejects(Backfill161.run(BArgs(f)),/audit_integrity/);assert.equal(f.db.get(profile),undefined);});
test('v6161 policy change and failed transaction prevent stale or partial credit',async()=>{const {f,profile}=await oldParticipation();const p=await Backfill161.run(BArgs(f));const Policy=require('../functions/academy_foundation_policy.cjs');f.db.put('foundation_policies/participation_operations',{...Policy.DEFAULT,revision:1,pointsPerActivity:7});await assert.rejects(Backfill161.run(BArgs(f,{action:'claim',previewDigest:p.previewDigest})),/conflict/);const fresh=await Backfill161.run(BArgs(f));assert.equal(fresh.points,14);f.db.abort=true;await assert.rejects(Backfill161.run(BArgs(f,{action:'claim',previewDigest:fresh.previewDigest})),/aborted/);assert.equal(f.db.get(profile),undefined);});
test('v6161 normal first-participation rewards are not granted again by migration',async()=>{const f=ready();await publish(f);await training(f,student,'answer',{assignmentId,cohortId:'cohort_1',answerText:'هذا شرح مفصل للتدريب',expectedAssignmentRevision:3,expectedRevision:0});const p=await Backfill161.run(BArgs(f));assert.equal(p.already,1);assert.equal(p.eligible,0);assert.equal((await Backfill161.run(BArgs(f,{action:'claim',previewDigest:p.previewDigest}))).claimed,0);});

test('v6163 local policy is used by verified training transactions and course progress while legacy score remains stable',async()=>{
 const f=ready();await publish(f);f.db.put(`${root}/academy_participation_policies/current`,{revision:1,override:{pointsPerActivity:37,pointsPerLevel:50,firstBadge:true,lessonBadge:false,loadedBadge:false}});
 await training(f,student,'answer',{assignmentId,cohortId:'cohort_1',answerText:'هذا شرح مفصل للتدريب',expectedAssignmentRevision:3,expectedRevision:0});
 await quiz(f,student,'attempt',{quizId,cohortId:'cohort_1',expectedQuizRevision:3,expectedRevision:0,choices:[0,0]});
 const r=await course(f,student,{recognitionPolicyVersion:1});assert.equal(r.configuredRecognition.points,74);assert.equal(r.configuredRecognition.level,2);assert.equal(r.recognition.points,20);
 const profile=W161.refs(f.db.collection('institutions').doc(I),student.uid).profile.path;assert.equal(f.db.get(profile).points,74);assert.ok([...f.db.docs].filter(([k])=>k.startsWith(profile+'/events/')).every(([,v])=>v.policySource==='institution'&&v.points===37));
});
test('v6163 historical preview invalidated by local policy change and new receipts use exact local policy',async()=>{
 const {f,profile}=await oldParticipation();const before=await Backfill161.run(BArgs(f));f.db.put(`${root}/academy_participation_policies/current`,{revision:1,override:{pointsPerActivity:23,pointsPerLevel:100,firstBadge:true,lessonBadge:true,loadedBadge:true}});
 await assert.rejects(Backfill161.run(BArgs(f,{action:'claim',previewDigest:before.previewDigest})),/conflict/);const fresh=await Backfill161.run(BArgs(f));assert.equal(fresh.points,46);await Backfill161.run(BArgs(f,{action:'claim',previewDigest:fresh.previewDigest}));assert.equal(f.db.get(profile).points,46);assert.ok([...f.db.docs].filter(([k])=>k.startsWith(profile+'/events/')).every(([,v])=>v.policySource==='institution'&&v.origin==='verified_backfill'));
});

const Batch166=require('../functions/academy_wallet_batch_backfill.cjs');
const batchRoot={uid:'root_01',token:{email_verified:true,platformRoot:true}};
const liveStudent166=async uid=>({uid,disabled:false,emailVerified:true,customClaims:{role:'student',institutionId:uid==='foreign'?'school_02':I}});
const batchInput166=(students=[{studentUid:student.uid,previewDigest:null}],patch={})=>({institutionId:I,courseId:'course_1',cohortId:'cohort_1',lessonId,action:'preview',students,reason:'Verified historical training migration',...patch});
const batch166=(f,input=batchInput166(),patch={})=>Batch166.run({db:f.db,auth:batchRoot,input,lookupUser:liveStudent166,verifyActor:async()=>{},timestamp:()=>'<now>',...patch});
test('v6166 administrative batch previews verified student and excludes foreign member, then attributes claim to administrator',async()=>{const {f,profile}=await oldParticipation();const p=await batch166(f,batchInput166([{studentUid:student.uid,previewDigest:null},{studentUid:'foreign',previewDigest:null}]));assert.equal(p.points,20);assert.equal(p.partial,true);assert.equal(p.items[1].status,'ineligible');assert.equal(f.db.get(profile),undefined);const r=await batch166(f,batchInput166([{studentUid:student.uid,previewDigest:p.items[0].previewDigest}],{action:'claim'}));assert.equal(r.claimed,2);assert.equal(f.db.get(profile).points,20);const audit=[...f.db.docs.values()].find(v=>v.administrative===true);assert.equal(audit.actor,batchRoot.uid);assert.equal(audit.studentUid,student.uid);assert.equal(audit.reason,'Verified historical training migration');assert.ok(audit.createdAtMs>0);});
test('v6166 preview bound to actor, reason and evidence; replay cannot award twice',async()=>{const {f,profile}=await oldParticipation();const p=await batch166(f);const claim=batchInput166([{studentUid:student.uid,previewDigest:p.items[0].previewDigest}],{action:'claim'});assert.equal((await batch166(f,claim,{auth:{...batchRoot,uid:'root_02'}})).items[0].status,'conflict');assert.equal((await batch166(f,{...claim,reason:'Different justified reason'})).items[0].status,'conflict');assert.equal(f.db.get(profile),undefined);assert.equal((await batch166(f,claim)).claimed,2);assert.equal((await batch166(f,claim)).items[0].status,'conflict');assert.equal(f.db.get(profile).points,20);});
test('v6166 batch rejects duplicate, malformed, over-limit and non-root payloads before writes',async()=>{const {f}=await oldParticipation();await assert.rejects(batch166(f,batchInput166(),{auth:student}),/root/);for(const students of [[{studentUid:'a/b',previewDigest:null}],[{studentUid:student.uid,previewDigest:null},{studentUid:student.uid,previewDigest:null}],Array.from({length:9},(_,i)=>({studentUid:`s${i}`,previewDigest:null}))])await assert.rejects(batch166(f,batchInput166(students)),/invalid_wallet_batch/);await assert.rejects(batch166(f,{...batchInput166(),points:1000}),/request/);});
test('v6166 live student movement after preview prevents administrative claim',async()=>{const {f,profile}=await oldParticipation();const p=await batch166(f);let reads=0;const r=await batch166(f,batchInput166([{studentUid:student.uid,previewDigest:p.items[0].previewDigest}],{action:'claim'}),{lookupUser:async uid=>({...await liveStudent166(uid),disabled:++reads===2})});assert.equal(r.items[0].status,'ineligible');assert.equal(f.db.get(profile),undefined);});
test('v6166 stale evidence or transaction abort cannot create partial wallet or audit',async()=>{const {f,profile}=await oldParticipation();const p=await batch166(f),claim=batchInput166([{studentUid:student.uid,previewDigest:p.items[0].previewDigest}],{action:'claim'});f.db.abort=true;assert.equal((await batch166(f,claim)).items[0].status,'failed');assert.equal(f.db.get(profile),undefined);assert.equal([...f.db.docs.values()].some(v=>v.administrative===true),false);});

test('cross-course recommendation service integrates verified training evidence and excludes an unauthorized context',async()=>{
 const f=ready();await publish(f);
 const {run}=require('../functions/academy_cross_course_recommendation_service.cjs');
 const report=await run({db:f.db,auth:student,input:{institutionId:I,courses:[{courseId:'course_1',cohortId:'cohort_1',cursor:null},{courseId:'missing_course',cohortId:'cohort_1',cursor:null}]},verifyActor:async(a,inst)=>{assert.equal(a,student);assert.equal(inst,I);}});
 assert.equal(report.courses[0].status,'available');assert.equal(report.courses[1].status,'unavailable');assert.equal(report.items.length,1);assert.equal(report.items[0].remaining,2);assert.equal(report.items[0].returned,0);assert.doesNotMatch(JSON.stringify(report),/correctIndex|answerText|studentUid/);
});

test('verified learning directory uses real admission and enrollment receipts',async()=>{
  const f=ready(),discover=require('../functions/academy_discovery_service.cjs').run;
  f.db.get(`${root}/academy_catalog/program_1`).title='البرنامج المعتمد';
  const call=(action,extra={},auth=student)=>discover({db:f.db,auth,input:{institutionId:I,action,cursor:null,...extra},verifyActor:async()=>{}});
  const cohorts=await call('cohorts');assert.equal(cohorts.items.length,1);assert.equal(cohorts.items[0].cohortId,'cohort_1');
  const ctx={departmentId:'dept_1',cohortId:'cohort_1'};
  const programs=await call('programs',ctx);assert.equal(programs.items[0].programId,'program_1');
  const courses=await call('courses',{...ctx,programId:'program_1'});assert.equal(courses.items[0].courseId,'course_1');
  assert.deepEqual((await call('cohorts',{},other)).items,[]);
  await assert.rejects(call('courses',{...ctx,programId:'program_1'},other));
  f.db.get(`${root}/academy_program_admissions/program_1/audit/${student.uid}_r2`).digest='invalid';
  assert.deepEqual((await call('programs',ctx)).items,[]);
  await assert.rejects(call('courses',{...ctx,programId:'program_1'}));
});

// Exercise the actual historical migration transactions with an independently
// completed extended audit, rather than mocking the authorization result.
const Jobs173=require('../functions/academy_wallet_audit_jobs.cjs');
const hash173=value=>require('node:crypto').createHash('sha256').update(JSON.stringify(value)).digest('hex');
async function seedExtended173(f,profile,n){
 f.db.put(profile,{institutionId:I,studentUid:student.uid,points:n*10,assignmentCount:n,quizCount:0,revision:n});
 for(let i=1;i<=n;i++){const activityId=`historic_other_${i}`;f.db.put(`${profile}/events/${hash173(['assignment',activityId])}`,{institutionId:I,studentUid:student.uid,kind:'assignment',activityId,courseId:'other_course',lessonId:'other_lesson',evidenceId:`old_evidence_${i}`,evidenceRevision:1,points:10,policyRevision:0,walletRevision:i,awardedAtMs:1});}
}
const auditNow173=1800000000000;
async function auditExtended173(f){
 const run=(action,j)=>Jobs173.run({db:f.db,auth:batchRoot,input:{institutionId:I,studentUid:student.uid,action,...(j?{expectedDigest:j.digest}:{})},lookupStudent:liveStudent166,now:auditNow173,timestamp:()=>'<now>'});
 let {job}=await run('start');while(job.status==='running')({job}=await run('step',job));assert.equal(job.status,'complete');assert.equal(job.matches,true);return job;
}
test('large-wallet migration requires extended audit; v6174 rechecks appended receipts without extending freshness',async()=>{
 const {f,profile}=await oldParticipation();await seedExtended173(f,profile,2001);
 const args=(patch={})=>({...BArgs(f,patch),now:auditNow173});
 await assert.rejects(Backfill161.run(args()),/extended_audit_required/);
 const j=await auditExtended173(f);const p=await Backfill161.run(args());assert.equal(p.eligible,2);assert.equal(p.remainingCapacity,Jobs173.MAX-2001);assert.equal(p.canClaim,true);
 const r=await Backfill161.run(args({action:'claim',previewDigest:p.previewDigest}));assert.equal(r.claimed,2);assert.equal(f.db.get(profile).revision,2003);assert.equal(f.db.get(profile).points,20030);
 await assert.rejects(Backfill161.run(args({action:'claim',previewDigest:p.previewDigest})),/backfill_conflict/);
 assert.equal((await Backfill161.run(args())).already,2);
 assert.equal(f.db.get(Jobs173.refFor(f.db.collection('institutions').doc(I),student.uid).path).digest,j.digest);
 await auditExtended173(f);assert.equal((await Backfill161.run(args())).already,2);
});
test('v6173 large-wallet administrative migration explains missing audit and preserves source',async()=>{
 const {f,profile}=await oldParticipation();await seedExtended173(f,profile,2001);const before=f.db.get(profile).revision;
 const r=await batch166(f,batchInput166(),{now:auditNow173});assert.equal(r.items[0].status,'audit_required');assert.equal(r.partial,true);assert.equal(f.db.get(profile).revision,before);
});
test('v6173 direct verified backfill can cross old 2000-receipt boundary',async()=>{
 const {f,profile}=await oldParticipation();await seedExtended173(f,profile,1999);const args=(patch={})=>({...BArgs(f,patch),now:auditNow173});const p=await Backfill161.run(args());assert.equal(p.canClaim,true);await Backfill161.run(args({action:'claim',previewDigest:p.previewDigest}));assert.equal(f.db.get(profile).revision,2001);await assert.rejects(Backfill161.run(args()),/extended_audit_required/);
});

const Directory178=require('../functions/academy_backfill_directory_service.cjs');
const directory178=(f,input,patch={})=>Directory178.run({db:f.db,auth:batchRoot,input:{institutionId:I,courseId:'course_1',cursor:null,...input},lookupUser:liveStudent166,verifyActor:async()=>{},timestamp:()=>'<now>',...patch});
test('v6178 discovers published lessons and approved cohorts, then previews and claims verified roster evidence',async()=>{
 const {f,profile}=await oldParticipation();
 const lessons=await directory178(f,{action:'lessons'});assert.equal(lessons.items[0].lessonId,lessonId);
 const cohorts=await directory178(f,{action:'cohorts'});assert.deepEqual(cohorts.items.map(x=>x.cohortId),['cohort_1']);
 const preview=await directory178(f,{action:'preview',cohortId:'cohort_1',lessonId,reason:'Verified historical training migration'});assert.equal(preview.scanned,1);assert.equal(preview.points,20);assert.equal(f.db.get(profile),undefined);
 const r=await batch166(f,batchInput166([{studentUid:student.uid,previewDigest:preview.items[0].previewDigest}],{action:'claim'}));assert.equal(r.claimed,2);assert.equal(f.db.get(profile).points,20);
});
test('v6178 paginates sparse roster without exposing foreign or forged memberships',async()=>{
 const {f}=await oldParticipation();for(let i=0;i<9;i++)f.db.put(`${root}/academy_department_memberships/bad_${i}`,{institutionId:'foreign',departmentId:'dept_1',cohortId:'cohort_1',studentUid:'other',active:true});
 const input={action:'preview',cohortId:'cohort_1',lessonId,reason:'Verified historical training migration'};
 let cursor=null,scanned=0,excluded=0,items=[];do{const p=await directory178(f,{...input,cursor});scanned+=p.scanned;excluded+=p.excluded;items.push(...p.items);cursor=p.nextCursor;}while(cursor);assert.equal(scanned,10);assert.equal(excluded,9);assert.equal(items.length,1);assert.equal(items[0].studentUid,student.uid);
});
test('v6178 refuses forged cohort audit, unknown course, non-root and malformed actions',async()=>{
 const {f}=await oldParticipation();const input={action:'preview',cohortId:'cohort_1',lessonId,reason:'Verified historical training migration'};
 await assert.rejects(directory178(f,input,{auth:student}),/root/);
 await assert.rejects(directory178(f,{action:'constructor'}),/request/);
 await assert.rejects(directory178(f,{...input,courseId:'missing'}));
 f.db.get(`${root}/academy_department_audit/cohort_1_r3`).digest='forged';
 assert.deepEqual((await directory178(f,{action:'cohorts'})).items,[]);await assert.rejects(directory178(f,input),/cohort/);
});
test('v6178 directory rechecks root authorization before returning results',async()=>{const {f}=await oldParticipation();let checks=0;await assert.rejects(directory178(f,{action:'lessons'},{verifyActor:async()=>{if(++checks===2)throw Error('foundation_session_revoked');}}),/revoked/);});

const Plan178=require('../functions/academy_backfill_plan_service.cjs');
const planArgs178=(f,input,extra={})=>({db:f.db,auth:batchRoot,input:{institutionId:I,...input},lookupUser:liveStudent166,verifyActor:async()=>{},timestamp:()=>'<now>',clock:()=>1800000000000,...extra});
const plan178=(f,input,extra={})=>Plan178.run(planArgs178(f,input,extra));
const planStep178=(f,job,action,extra={})=>plan178(f,{action,jobId:job.id,expectedRevision:job.revision},extra);
async function planStart178(f){f.db.put(root,{});return (await plan178(f,{action:'start',jobId:null,expectedRevision:0,courseId:'course_1',cohortId:'cohort_1',reason:'Verified historical training migration'})).job;}
test('v6178 persistent plan previews before award, resumes from storage, and completes verified course scan',async()=>{const {f,profile}=await oldParticipation();let j=await planStart178(f);assert.equal(j.status,'ready');j=(await planStep178(f,j,'preview')).job;assert.equal(j.status,'pending');assert.equal(j.pending.points,20);assert.equal(j.pending.students,1);assert.equal(f.db.get(profile),undefined);assert.equal((await plan178(f,{action:'get'})).job.revision,j.revision);assert.doesNotMatch(JSON.stringify(j),/previewDigest|studentUid/);const r=await planStep178(f,j,'approve');assert.equal(r.job.counts.claimed,2);assert.equal(f.db.get(profile).points,20);await assert.rejects(planStep178(f,j,'approve'),/conflict/);j=(await planStep178(f,r.job,'preview')).job;assert.equal(j.status,'complete');});
test('v6178 skip and cancellation do not award points, another root cannot access the job',async()=>{const {f,profile}=await oldParticipation();let j=await planStart178(f);assert.equal((await plan178(f,{action:'get'},{auth:{...batchRoot,uid:'root_02'}})).job,null);j=(await planStep178(f,j,'preview')).job;j=(await planStep178(f,j,'skip')).job;assert.equal(j.counts.skipped,1);j=(await planStep178(f,j,'cancel')).job;assert.equal(j.status,'cancelled');assert.equal(f.db.get(profile),undefined);});
test('v6178 concurrent approval is single winner, stale plan scope and invalid start rejected',async()=>{const {f,profile}=await oldParticipation();let j=await planStart178(f);await assert.rejects(plan178(f,{action:'start',jobId:j.id,expectedRevision:j.revision,courseId:'course_1',cohortId:'cohort_1',reason:'Verified historical training migration'}),/active/);j=(await planStep178(f,j,'preview')).job;const results=await Promise.allSettled([planStep178(f,j,'approve'),planStep178(f,j,'approve')]);assert.equal(results.filter(x=>x.status==='fulfilled').length,1);assert.equal(f.db.get(profile).points,20);});
test('v6178 interrupted execution can recover only after lease expiry, no automatic award',async()=>{const {f,profile}=await oldParticipation();let j=await planStart178(f);j=(await planStep178(f,j,'preview')).job;let checks=0;await assert.rejects(planStep178(f,j,'approve',{verifyActor:async()=>{if(++checks===3)throw Error('foundation_session_revoked');}}),/revoked/);j=(await plan178(f,{action:'get'})).job;assert.equal(j.status,'executing');await assert.rejects(planStep178(f,j,'recover'),/recoverable/);j=(await planStep178(f,j,'recover',{clock:()=>1800000000000+600001})).job;assert.equal(j.status,'ready');assert.equal(j.counts.recoveries,1);assert.equal(f.db.get(profile),undefined);});
test('v6178 expired job refuses approval and allows cancellation',async()=>{const {f,profile}=await oldParticipation();let j=await planStart178(f);j=(await planStep178(f,j,'preview')).job;const extra={clock:()=>j.expiresAtMs};await assert.rejects(planStep178(f,j,'approve',extra),/expired/);assert.equal((await planStep178(f,j,'cancel',extra)).job.status,'cancelled');assert.equal(f.db.get(profile),undefined);});

test('v6178 guard is rechecked inside the actual award transaction before writes',async()=>{const {f,profile}=await oldParticipation();const p=await batch166(f);let guardChecks=0;const r=await batch166(f,batchInput166([{studentUid:student.uid,previewDigest:p.items[0].previewDigest}],{action:'claim'}),{guard:async()=>{if(++guardChecks===2)throw Error('backfill_plan_lease_lost');}});assert.equal(guardChecks,2);assert.equal(r.items[0].status,'failed');assert.equal(f.db.get(profile),undefined);});
test('v6178 plan checks updated evidence rather than blindly issuing previewed points',async()=>{const {f,profile}=await oldParticipation();let j=await planStart178(f);j=(await planStep178(f,j,'preview')).job;f.db.get(`${root}/academy_program_admissions/program_1/audit/${student.uid}_r2`).digest='forged';const r=await planStep178(f,j,'approve');assert.equal(r.outcome.claimed,0);assert.equal(r.outcome.partial,true);assert.equal(r.job.counts.partial,1);assert.equal(f.db.get(profile),undefined);});

test('v6178 institution course directory rejects courses with invalid ancestry and supports sparse pages',async()=>{const {f}=await oldParticipation();f.db.put(`${root}/academy_catalog/bad_course`,{recordId:'bad_course',institutionId:I,type:'course',status:'published',parentId:'missing',outline:[]});const r=await Directory178.run({...planArgs178(f,{action:'courses',cursor:null})});assert.deepEqual(r.items.map(v=>v.courseId),['course_1']);assert.equal(r.excluded,1);});
