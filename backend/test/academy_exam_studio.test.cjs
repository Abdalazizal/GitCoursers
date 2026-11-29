'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {runExamStudio,saveExam,decideExam} = require('../functions/academy_exam_studio.cjs');
const {runExamDesk} = require('../functions/academy_exam_lifecycle.cjs');
const {accessKey} = require('../functions/academy_department_enterprise_transaction.cjs');
const {setup,people,institutionId,departmentId,examId,root} = require('./fixtures/exam_workflow.cjs');
const {teacher,reviewer,student,coordinator} = people;

const params = (f,auth,input) => ({db:f.db,getUser:f.getUser,now:f.now,serverTimestamp:f.now,auth,
  input:{institutionId,expectedActorUid:auth.uid,...input}});
const call = (f,auth,action,fields={}) => runExamStudio(params(f,auth,{action,...fields}));
const manage = (f,auth,action,id,revision,more={}) => decideExam(params(f,auth,
  {departmentId,action,examId:id,expectedRevision:revision,...more}));
function exam(id='exam_b', extra={}) {
  return {institutionId,departmentId,examId:id,cohortId:'cohort_1',courseId:'track_1',
    title:'Applied mathematics',resourceId:'room_1',startAt:'2026-11-24T06:00:00Z',
    endAt:'2026-11-24T07:00:00Z',proctorUids:[teacher.uid],examKind:'final',passPoints:3,
    outcomeIds:['addition'],questions:[{id:'q1',kind:'essay',stem:'Explain addition',
      points:5,rubric:'Accuracy and clarity',outcomeIds:['addition']}],...extra};
}
const save = (f,author,definition,revision=0) => saveExam(params(f,author,{...definition,expectedRevision:revision}));
const put = (f,collection,id,body) => f.db.put(root+'/'+collection+'/'+id,body);
async function submit(f,definition) {
  await save(f,teacher,definition);
  await manage(f,teacher,'submit',definition.examId,1);
}

test('staff studio lists authorized departments and verified scheduling resources',async()=>{
  const f = await setup();
  const depts = await call(f,teacher,'departments');
  assert.deepEqual(depts,{items:[{id:departmentId,title:departmentId,rights:['view','edit','schedule']}],nextCursor:null});
  assert.deepEqual(await call(f,teacher,'resources',{departmentId}),{
    cohorts:[{id:'cohort_1',title:'Group',courseId:'track_1'}],resources:[{id:'room_1',title:'Hall'}],
    proctors:[{uid:teacher.uid,title:'Lecturer'}]});
  f.identities.get(teacher.uid).disabled = true;
  assert.deepEqual((await call(f,reviewer,'resources',{departmentId})).proctors,[]);
  await assert.rejects(call(f,teacher,'resources',{departmentId}),/permission_denied/);
});

test('published schedule preview returns totals without loading attendance or creating documents',async()=>{
  const f = await setup();
  for (const key of [...f.db.rows.keys()]) if (key.includes('/academy_department_attendance/')) f.db.rows.delete(key);
  const prior = structuredClone(f.db.rows);
  const {quality,...preview} = await call(f,teacher,'preview',{departmentId,exam:exam()});
  assert.equal(quality.issueCount,0);
  assert.equal(quality.pointAlignmentPercent,100);
  assert.deepEqual(preview,
    {maxPoints:5,questionCount:1,coverage:{outcomes:[{outcomeId:'addition',questionCount:1,points:5}],uncoveredOutcomeIds:[],undeclaredOutcomeIds:[],unlinkedQuestions:0},conflicts:[]});
  assert.deepEqual(f.db.rows,prior);
});

test('authoring, independent publication and opening a registered student sitting share an exam definition',async()=>{
  const f = await setup();
  await manage(f,reviewer,'cancel',examId,3,{reason:'Replace definition before the sitting.'});
  const definition = exam('new_final',{startAt:'2026-11-17T06:10:00Z',endAt:'2026-11-17T07:00:00Z'});
  const first = await save(f,teacher,definition);
  assert.deepEqual(first,{examId:'new_final',revision:1,status:'draft'});
  const draft = await call(f,teacher,'get',{departmentId,examId:first.examId});
  assert.equal(draft.exam.questions[0].rubric,'Accuracy and clarity');
  assert.equal(draft.canReview,false);
  await manage(f,teacher,'submit',first.examId,1);
  assert.equal((await call(f,reviewer,'get',{departmentId,examId:first.examId})).canReview,true);
  const approved = await manage(f,reviewer,'approve',first.examId,2);
  assert.equal(approved.revision,3);
  assert.equal(approved.status,'approved');
  const view = await runExamDesk(params(f,student,{action:'view',examId:first.examId}));
  assert.equal(view.exam.title,definition.title);
  assert.deepEqual(view.exam.questions,[]);
  await runExamDesk(params(f,student,{action:'start',examId:first.examId}));
  const paper = await runExamDesk(params(f,student,{action:'view',examId:first.examId}));
  assert.equal(paper.exam.questions[0].stem,'Explain addition');
  assert.equal(paper.exam.questions[0].rubric,undefined);
  await assert.rejects(manage(f,reviewer,'cancel',first.examId,3,{reason:'Cancel after start'}),/has_attempts/);
});

test('students, stale actors and out-of-department staff cannot inspect or overwrite an exam',async()=>{
  const f = await setup();
  for(const [action,extra] of [['departments',{}],['get',{departmentId,examId}],
    ['list',{departmentId}],['resources',{departmentId}],['preview',{departmentId,exam:exam()}]])
    await assert.rejects(call(f,student,action,extra),/permission_denied/);
  await assert.rejects(save(f,student,exam()),/permission_denied/);
  await assert.rejects(call(f,teacher,'get',{departmentId,examId,expectedActorUid:reviewer.uid}),/permission_denied/);
  await assert.rejects(saveExam(params(f,teacher,{...exam(),expectedRevision:0,expectedActorUid:reviewer.uid})),/permission_denied/);
  await assert.rejects(manage(f,reviewer,'cancel',examId,3,{expectedActorUid:teacher.uid,reason:'cancel'}),/permission_denied/);
  put(f,'academy_examinations','other_exam',{...f.db.rows.get(root+'/academy_examinations/'+examId),
    examId:'other_exam',departmentId:'other_department'});
  await assert.rejects(call(f,teacher,'get',{departmentId,examId:'other_exam'}),/permission_denied/);
  await assert.rejects(save(f,teacher,exam('other_exam')),/permission_denied/);
  f.db.rows.delete(root+'/academy_department_access/'+accessKey(departmentId,teacher.uid));
  assert.deepEqual((await call(f,teacher,'departments')).items,[]);
  await assert.rejects(call(f,teacher,'list',{departmentId}),/permission_denied/);
});

test('publication validates the live timetable, selected track, room and current proctor identity',async()=>{
  const f = await setup();
  await submit(f,exam());
  const check = async (overrides,why) =>
    assert.rejects(call(f,reviewer,'preview',{departmentId,exam:exam('other',overrides)}),why);
  await check({startAt:'2026-11-24T06:10:00Z',endAt:'2026-11-24T07:01:00Z'},/occurrence_mismatch/);
  await check({resourceId:'invented_room'},/occurrence_mismatch/);
  await check({courseId:'wrong_track'},/course_or_term_mismatch/);
  await check({proctorUids:[coordinator.uid]},/exam_proctor_unavailable/);
  await check({startAt:'2027-01-05T06:00:00Z',endAt:'2027-01-05T06:30:00Z'},/course_or_term_mismatch/);
  f.identities.get(teacher.uid).disabled = true;
  await assert.rejects(manage(f,reviewer,'approve','exam_b',2),/exam_proctor_unavailable/);
  f.identities.get(teacher.uid).disabled = false;
  const track = f.db.rows.get(root+'/academy_catalog/track_1');
  put(f,'academy_catalog','track_1',{...track,status:'retired'});
  await assert.rejects(manage(f,reviewer,'approve','exam_b',2),/course_not_published/);
  assert.deepEqual((await call(f,reviewer,'resources',{departmentId})).cohorts,[]);
  assert.equal(f.db.rows.get(root+'/academy_examinations/exam_b').revision,2);
  assert.equal(f.byCollection('academy_exam_schedule_fences').length,0);
});

test('holiday approval after preview invalidates publication; undoing a stale preview has no effect',async()=>{
  const f = await setup();
  await submit(f,exam());
  assert.deepEqual((await call(f,reviewer,'preview',{departmentId,exam:exam()})).conflicts,[]);
  await f.departmentRecord('holiday','holiday',{title:'Closure',termId:'term_1',date:'2026-11-24',reason:'Campus closure.'});
  await assert.rejects(manage(f,reviewer,'approve','exam_b',2),/occurrence_mismatch/);
  assert.equal(f.db.rows.get(root+'/academy_examinations/exam_b').status,'submitted');
});

test('stale edits fail, review rejection is recoverable, and any previous editor stays ineligible to review',async()=>{
  const f = await setup();
  await save(f,coordinator,exam());
  await assert.rejects(save(f,teacher,exam(),0),/revision_conflict/);
  await save(f,teacher,exam('exam_b',{title:'Updated paper'}),1);
  await assert.rejects(manage(f,coordinator,'submit','exam_b',2),/permission_denied/);
  await manage(f,teacher,'submit','exam_b',2);
  assert.equal((await call(f,coordinator,'get',{departmentId,examId:'exam_b'})).canReview,false);
  await assert.rejects(manage(f,coordinator,'approve','exam_b',3),/separation_of_duties/);
  await assert.rejects(manage(f,reviewer,'reject','exam_b',3,{reason:'  '}),/invalid_text/);
  await manage(f,reviewer,'reject','exam_b',3,{reason:'Clarify the rubric.'});
  assert.equal((await call(f,teacher,'get',{departmentId,examId:'exam_b'})).exam.reason,'Clarify the rubric.');
  await save(f,teacher,exam(),4);
  await manage(f,teacher,'submit','exam_b',5);
  await manage(f,reviewer,'approve','exam_b',6);
  await assert.rejects(save(f,teacher,exam(),7),/exam_locked/);
});

test('separate submissions sharing a slot cannot both be approved',async()=>{
  const f = await setup();
  await submit(f,exam('paper_a')); await submit(f,exam('paper_b'));
  const operations = await Promise.allSettled(['paper_a','paper_b'].map(id=>manage(f,reviewer,'approve',id,2)));
  assert.equal(operations.filter(r=>r.status==='fulfilled').length,1);
  assert.match(operations.find(r=>r.status==='rejected').reason.message,/exam_schedule_conflict/);
  const fence = f.db.rows.get(root+'/academy_exam_schedule_fences/2026-11-24');
  assert.equal(fence.version,1);
  const [winner,loser] = ['paper_a','paper_b'].sort((a,b)=>
    f.db.rows.get(root+'/academy_examinations/'+b).revision-f.db.rows.get(root+'/academy_examinations/'+a).revision);
  const result = await call(f,teacher,'preview',{departmentId,exam:exam(loser)});
  assert.deepEqual(result.conflicts,[{examId:winner,sharedCohort:true,sharedResource:true,sharedProctor:true}]);
});

test('conflict detection masks foreign department exam IDs and respects the exclusive end boundary',async()=>{
  const f = await setup();
  const other = {...exam('private_id',{departmentId:'private_dept',cohortId:'elsewhere',resourceId:'other_room'}),
    status:'approved',startAt:'2026-11-24T05:30:00.000Z',endAt:'2026-11-24T06:15:00.000Z'};
  put(f,'academy_examinations',other.examId,other);
  const result = await call(f,teacher,'preview',{departmentId,exam:exam()});
  assert.deepEqual(result.conflicts,[{examId:null,sharedCohort:false,sharedResource:false,sharedProctor:true}]);
  put(f,'academy_examinations',other.examId,{...other,endAt:'2026-11-24T06:00:00.000Z'});
  assert.deepEqual((await call(f,teacher,'preview',{departmentId,exam:exam()})).conflicts,[]);
});

test('definition list paginates over filtered states and audits each returned record',async()=>{
  const f = await setup();
  for (let i=0;i<9;i++) await save(f,teacher,exam('a'+i));
  const first = await call(f,reviewer,'list',{departmentId,status:'approved'});
  assert.deepEqual(first.items,[]);
  assert.equal(first.nextCursor,'a7');
  const last = await call(f,reviewer,'list',{departmentId,status:'approved',cursor:first.nextCursor});
  assert.deepEqual(last.items.map(r=>r.examId),[examId]);
  assert.equal(last.nextCursor,null);
  assert.deepEqual(Object.keys(last.items[0]).sort(),['editorUid','examId','revision','startAt','status','title']);
  const ref = root+'/academy_examinations/'+examId;
  f.db.put(ref,{...f.db.rows.get(ref),title:'edited outside the workflow'});
  await assert.rejects(call(f,reviewer,'list',{departmentId,status:'approved',cursor:first.nextCursor}),/audit_integrity_failed/);
});

test('a stored live resource must retain its departmental approval receipt',async()=>{
  const f = await setup();
  const room = root+'/academy_department_records/room_1';
  const record = f.db.rows.get(room);
  f.db.put(room,{...record,current:{...record.current,title:'altered'}});
  await assert.rejects(call(f,teacher,'resources',{departmentId}),/audit_integrity_failed/);
  await assert.rejects(call(f,teacher,'preview',{departmentId,exam:exam()}),/audit_integrity_failed/);
});

test('preview inherits request scope; copied definitions cannot set workflow fields or cross into another institution',async()=>{
  const f = await setup();
  const raw = exam();
  delete raw.institutionId; delete raw.departmentId;
  assert.equal((await call(f,teacher,'preview',{departmentId,exam:raw})).maxPoints,5);
  for (const foreign of [{institutionId:'elsewhere'},{departmentId:'another'}])
    await assert.rejects(call(f,teacher,'preview',{departmentId,exam:{...raw,...foreign}}),/permission_denied/);
  await save(f,teacher,exam());
  const copy = (await call(f,teacher,'get',{departmentId,examId:'exam_b'})).exam;
  await save(f,teacher,{...copy,status:'approved',maxPoints:1000,reviewerUid:'fake'},1);
  const stored = (await call(f,teacher,'get',{departmentId,examId:'exam_b'})).exam;
  assert.equal(stored.status,'draft'); assert.equal(stored.reviewerUid,null); assert.equal(stored.maxPoints,5);
  await assert.rejects(save(f,teacher,exam('__bad__')),/reserved_exam_identifier/);
  await assert.rejects(save(f,teacher,exam('other',{questions:[{...raw.questions[0],id:'__key__'}]})),
    /reserved_exam_identifier/);
});

const findSlots = (f,more={}) => call(f,teacher,'slots',{
  departmentId,cohortId:'cohort_1',from:'2026-11-22',to:'2026-11-28',...more});

test('slot picker converts audited Aden lessons into the same instants accepted by exam preview',async()=>{
  const f = await setup();
  const result = await findSlots(f);
  assert.deepEqual(result,{timeZone:'Asia/Aden',items:[{date:'2026-11-24',startMinute:540,endMinute:600,
    sessionId:'session_1',cohortId:'cohort_1',resourceId:'room_1',
    startAt:'2026-11-24T06:00:00.000Z',endAt:'2026-11-24T07:00:00.000Z'}]});
  const {startAt,endAt,cohortId,resourceId} = result.items[0];
  const definition = exam('scheduled',{startAt,endAt,cohortId,resourceId});
  assert.deepEqual((await call(f,teacher,'preview',{departmentId,exam:definition})).conflicts,[]);
  await submit(f,definition);
  assert.equal((await manage(f,reviewer,'approve','scheduled',2)).status,'approved');
});

test('slot discovery follows moves originating before the range, cancellations and holidays',async()=>{
  const f = await setup();
  await f.departmentRecord('move','exception',{sessionId:'session_1',date:'2026-11-17',
    action:'move',newDate:'2026-11-23',startMinute:650,endMinute:700,reason:'Move this lesson to next week.'});
  await f.departmentRecord('cancel','exception',{sessionId:'session_1',date:'2026-11-24',
    action:'cancel',reason:'Cancel the originally planned session.'});
  const {items} = await findSlots(f);
  assert.equal(items.length,1);
  assert.equal(items[0].date,'2026-11-23');
  assert.equal(items[0].startAt,'2026-11-23T07:50:00.000Z');
  const f2 = await setup();
  await f2.departmentRecord('holiday','holiday',{title:'Holiday',termId:'term_1',date:'2026-11-24',reason:'Campus closed.'});
  assert.deepEqual((await findSlots(f2)).items,[]);
});

test('slot directory enforces scoped cohort, maximum week, valid range, current grants and approved dependencies',async()=>{
  const f = await setup();
  await assert.rejects(findSlots(f,{cohortId:'foreign_cohort'}),/permission_denied/);
  for(const dates of [{from:'2026-11-21'},{from:'2026-11-29'},{from:'2026-02-31'}])
    await assert.rejects(findSlots(f,dates),/invalid_slot_date_range/);
  const ref = root+'/academy_department_records/session_1';
  f.db.put(ref,{...f.db.rows.get(ref),revision:200});
  await assert.rejects(findSlots(f),/audit_integrity_failed/);
  f.db.rows.delete(root+'/academy_department_access/'+accessKey(departmentId,teacher.uid));
  await assert.rejects(findSlots(f),/permission_denied/);
});

test('nonexistent and repeated local clock boundaries are excluded while normal DST-zone Sundays remain selectable',async()=>{
  const f = await setup();
  await f.departmentRecord('ny_term','term',{title:'NY 2026',startDate:'2026-03-01',endDate:'2026-12-01',timeZone:'America/New_York'});
  await f.departmentRecord('ny_cohort','cohort',{title:'NY group',termId:'ny_term',specializationId:'spec_1',trackId:'track_1',capacityStudents:10});
  await f.departmentRecord('ny_enrollment','enrollment',{studentUid:student.uid,cohortId:'ny_cohort',
    enrolledOn:'2026-03-01',sourceReference:'registrar-reference'});
  await f.departmentRecord('ny_session','session',{title:'Early Sunday',termId:'ny_term',cohortId:'ny_cohort',
    trackId:'track_1',staffId:'staff_1',resourceId:'room_1',weekday:7,startMinute:90,endMinute:150});
  for (const date of ['2026-03-08','2026-11-01'])
    assert.deepEqual((await findSlots(f,{cohortId:'ny_cohort',from:date,to:date})).items,[]);
  const date='2026-11-08';
  const {items,timeZone}=await findSlots(f,{cohortId:'ny_cohort',from:date,to:date});
  assert.equal(timeZone,'America/New_York');
  assert.equal(items[0].startAt,date+'T06:30:00.000Z');
  assert.equal(items[0].endAt,date+'T07:30:00.000Z');
});
