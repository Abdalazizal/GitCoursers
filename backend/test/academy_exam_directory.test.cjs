'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {runExamDirectory} = require('../functions/academy_exam_directory.cjs');
const {runExamDesk} = require('../functions/academy_exam_lifecycle.cjs');
const D = require('../functions/academy_department_enterprise_logic.cjs');
const T = require('../functions/academy_department_enterprise_transaction.cjs');
const E = require('../functions/academy_examination_logic.cjs');
const {setup,people,institutionId,departmentId,examId,root} = require('./fixtures/exam_workflow.cjs');
const {student,outsider,teacher,classmate} = people;
const list = (f,auth,action,fields={}) => runExamDirectory({
  db:f.db,auth,input:{action,institutionId,...fields},getUser:f.getUser});
const q = {cohortId:'cohort_1'};

test('students discover their verified cohorts and approved exam metadata before roll call',async()=>{
  const f = await setup();
  for (const path of [...f.db.rows.keys()]) if (path.includes('/academy_department_attendance/')) f.db.rows.delete(path);
  assert.deepEqual(await list(f,student,'cohorts'),{items:[{id:'cohort_1',title:'Group'}],nextCursor:null});
  assert.deepEqual(await list(f,student,'exams',q),{items:[
    {id:examId,title:'Algebra final',startAt:'2026-11-17T06:00:00.000Z',endAt:'2026-11-17T07:00:00.000Z'}
  ],nextCursor:null});
  assert.deepEqual(await list(f,outsider,'cohorts'),{items:[],nextCursor:null});
  await assert.rejects(list(f,outsider,'exams',q),/permission_denied/);
  await assert.rejects(list(f,student,'exams',{cohortId:'unknown'}),/permission_denied/);
  await f.departmentRecord('enroll_1','enrollment',null,'retire',3);
  assert.deepEqual((await list(f,student,'cohorts')).items,[]);
  await assert.rejects(list(f,student,'exams',q),/permission_denied/);
});
test('exam pagination advances over a completely filtered page and never repeats visible items',async()=>{
  const f = await setup();
  const existing=f.db.rows.get(root+'/academy_examinations/'+examId);
  for (let i=7;i>=0;i--){
    const id='a'+i;
    f.db.put(root+'/academy_examinations/'+id,{...existing,examId:id,status:'draft',title:'unpublished'});
  }
  for(const id of ['z2','y2']){
    const exam={...existing,examId:id};
    f.db.put(root+'/academy_examinations/'+id,exam);
    const audit=f.db.rows.get(root+'/academy_examination_audit/'+examId+'_r3');
    f.db.put(root+'/academy_examination_audit/'+id+'_r3',{...audit,examId:id,digest:E.digest(exam)});
  }
  const first=await list(f,student,'exams',q);
  assert.deepEqual(first.items,[]);
  assert.ok(first.nextCursor);
  const last=await list(f,student,'exams',{...q,cursor:first.nextCursor});
  assert.deepEqual(last.items.map(v=>v.id),[examId,'y2','z2']);
  assert.equal(last.nextCursor,null);
  for(const item of last.items)assert.deepEqual(Object.keys(item).sort(),['endAt','id','startAt','title']);
  await assert.rejects(list(f,student,'exams',{...q,cursor:'a/b'}),/invalid_identifier/);
});
test('discovery rejects stale identity, grant revocation, foreign institution and client-supplied student selectors',async()=>{
  const f=await setup();
  await assert.rejects(list(f,student,'attempts',{examId}),/permission_denied/);
  await assert.rejects(list(f,student,'cohorts',{studentUid:classmate.uid}),/invalid_directory_request/);
  await assert.rejects(list(f,teacher,'cohorts'),/permission_denied/);
  await assert.rejects(list(f,student,'cohorts',{institutionId:'other_org'}),/permission_denied/);
  f.identities.get(student.uid).disabled=true;
  await assert.rejects(list(f,student,'cohorts'),/permission_denied/);
  f.db.rows.delete(root+'/academy_department_access/'+T.accessKey(departmentId,teacher.uid));
  await assert.rejects(list(f,teacher,'attempts',{examId}),/permission_denied/);
});
test('the staff roster includes only attempt headers for one exam and verifies their audit',async()=>{
  const f = await setup();
  await runExamDesk({db:f.db,auth:student,input:{action:'start',institutionId,examId},now:f.now,getUser:f.getUser});
  await runExamDesk({db:f.db,auth:student,input:{action:'saveAnswers',institutionId,examId,
    expectedRevision:1,answers:{q2:'private unfinished essay'}},now:f.now,getUser:f.getUser});
  f.db.put(root+'/academy_exam_attempts/unrelated',{examId:'another',studentUid:classmate.uid});
  const attemptPath=[...f.db.rows.keys()].find(k=>k.includes('/academy_exam_attempts/')&&k.split('/').at(-1)!=='unrelated');
  assert.deepEqual(await list(f,teacher,'attempts',{examId}),{
    items:[{id:student.uid,status:'in_progress',revision:2}],nextCursor:null});
  const row=f.db.rows.get(attemptPath);
  f.db.put(attemptPath,{...row,status:'marked'});
  await assert.rejects(list(f,teacher,'attempts',{examId}),/attempt_integrity_failed/);
});
test('an approved exam in a different department or track cannot leak through a valid cohort query',async()=>{
  const f = await setup();
  const same=f.db.rows.get(root+'/academy_examinations/'+examId);
  f.db.put(root+'/academy_examinations/another_dept',{...same,examId:'another_dept',departmentId:'other'});
  f.db.put(root+'/academy_examinations/other_track',{...same,examId:'other_track',courseId:'other'});
  const result=await list(f,student,'exams',q);
  assert.deepEqual(result.items.map(x=>x.id),[examId]);
  const key=D.enrollmentKey(departmentId,q.cohortId,student.uid);
  f.db.rows.delete(root+'/academy_department_memberships/'+key);
  await assert.rejects(list(f,student,'exams',q),/permission_denied/);
});
test('account switching cannot list records for a previously selected user',async()=>{
  const f=await setup();
  await assert.rejects(list(f,classmate,'cohorts',{expectedActorUid:student.uid}),/permission_denied/);
  assert.equal((await list(f,classmate,'cohorts',{expectedActorUid:classmate.uid})).items[0].id,'cohort_1');
});
test('one retired or unpublished route does not hide another confirmed cohort',async()=>{
  const f=await setup();
  const otherTrack={...f.db.rows.get(root+'/academy_catalog/track_1'),recordId:'track_2'};
  f.db.put(root+'/academy_catalog/track_2',otherTrack);
  await f.departmentRecord('cohort_2','cohort',{title:'Second',termId:'term_1',specializationId:'spec_1',
    trackId:'track_2',capacityStudents:30});
  await f.departmentRecord('enroll_other','enrollment',{studentUid:student.uid,cohortId:'cohort_2',
    enrolledOn:'2026-09-03',sourceReference:'registrar-reference'});
  assert.equal((await list(f,student,'cohorts')).items.length,2);
  f.db.put(root+'/academy_catalog/track_2',{...otherTrack,status:'retired'});
  assert.deepEqual((await list(f,student,'cohorts')).items,[{id:'cohort_1',title:'Group'}]);
  await assert.rejects(list(f,student,'exams',{cohortId:'cohort_2'}),/permission_denied/);
  f.db.put(root+'/academy_catalog/track_2',otherTrack);
  await f.departmentRecord('enroll_other','enrollment',null,'retire',3);
  assert.deepEqual((await list(f,student,'cohorts')).items,[{id:'cohort_1',title:'Group'}]);
});
