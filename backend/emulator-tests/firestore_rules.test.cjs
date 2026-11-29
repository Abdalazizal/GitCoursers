'use strict';
// Run ONLY with Firestore Emulator and Firebase rules-unit-testing installed.
// No real Firebase project or real users are used in these tests.
const {test, before, after} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {initializeTestEnvironment, assertSucceeds, assertFails} =
  require('@firebase/rules-unit-testing');
const {doc, collection, query, where, getDoc, getDocs, setDoc, deleteDoc,
  serverTimestamp} = require('firebase/firestore');
let env;
before(async () => {
  env = await initializeTestEnvironment({projectId: 'demo-shca-rules',
    firestore: {rules: fs.readFileSync('firestore.rules', 'utf8')}});
});
after(async () => {if (env) await env.cleanup();});
const ctx = (uid, role, verified = true) => env.authenticatedContext(uid,
  {role, institutionId:'school1', email_verified:verified});

test('student cannot create institution design; teacher can create their own', async () => {
  const path = 'institutions/school1/studio_designs/studio1';
  const data = {ownerUid:'teacher1', content:'{}', schemaVersion:1,
    updatedAt:serverTimestamp()};
  await assertFails(setDoc(doc(ctx('student1','student').firestore(), path), data));
  await assertSucceeds(setDoc(doc(ctx('teacher1','teacher').firestore(), path), data));
  await assertSucceeds(getDoc(doc(ctx('student1','student').firestore(), path)));
  await assertFails(setDoc(doc(ctx('teacher2','teacher').firestore(), path),
    {...data, ownerUid:'teacher2'}));
  await assertSucceeds(deleteDoc(doc(ctx('admin1','admin').firestore(), path)));
});

test('other account cannot read cloud metrics or create trusted sources', async () => {
  await env.withSecurityRulesDisabled(async (admin) => {
    await setDoc(doc(admin.firestore(), 'users/student1/studio_metrics/current'),
      {ownerUid:'student1', schemaVersion:1, tasksCount:1, updatedAt:serverTimestamp()});
  });
  const path = 'users/student1/studio_metrics/current';
  await assertSucceeds(getDoc(doc(ctx('student1','student').firestore(), path)));
  await assertFails(getDoc(doc(ctx('student2','student').firestore(), path)));
  await assertFails(setDoc(doc(ctx('student1','student').firestore(), path),
    {ownerUid:'student1', tasksCount:500}));
  await assertFails(setDoc(doc(ctx('student1','student').firestore(),
    'users/student1/verified_tasks/t1'), {done:true}));
});

test('even institution admin cannot read or forge raw academic evidence from client',async()=>{
  const institutionIndex='institutions/school1/academy_evidence/student1_e_abc';
  const studentSource='users/student1/verified_academy_evidence/e_abc';
  await env.withSecurityRulesDisabled(async (admin)=>{
    await setDoc(doc(admin.firestore(),institutionIndex),{
      institutionId:'school1',studentUid:'student1',kind:'assessment',percent:95});
    await setDoc(doc(admin.firestore(),studentSource),{
      institutionId:'school1',kind:'assessment',percent:95});
  });
  for(const principal of [ctx('admin1','admin'),ctx('teacher1','teacher'),
    ctx('student1','student')]) {
    await assertFails(getDoc(doc(principal.firestore(),institutionIndex)));
    await assertFails(getDoc(doc(principal.firestore(),studentSource)));
    await assertFails(setDoc(doc(principal.firestore(),institutionIndex),{percent:100}));
    await assertFails(setDoc(doc(principal.firestore(),studentSource),{percent:100}));
  }
});
test('all client roles are denied direct institutional grading, corrections and approval audit',async()=>{
  const paths=['institutions/school1/academy_official_results/exam_001',
    'institutions/school1/academy_exam_objective_keys/exam_001_r1',
    'institutions/school1/academy_exam_question_bank/item1',
    'institutions/school1/academy_exam_question_bank_audit/item1_r1',
    'institutions/school1/academy_exam_schedule_fences/2026-11-17',
    'institutions/school1/academy_examinations/exam1',
    'institutions/school1/academy_examination_audit/exam1_r1',
    'institutions/school1/academy_exam_attempts/attempt1',
    'institutions/school1/academy_exam_attempt_audit/attempt1_r1',
    'institutions/school1/academy_official_audit/exam_001_r3',
    'institutions/school1/academy_evidence_amendments/student1_e_abc',
    'institutions/school1/academy_evidence_amendment_audit/student1_e_abc_r2',
    'institutions/school1/academy_evidence_amendment_event_keys/event_001'];
  await env.withSecurityRulesDisabled(async admin=>{
    for(const path of paths) await setDoc(doc(admin.firestore(),path),
      {institutionId:'school1',studentUid:'student1',status:'approved'});
  });
  for(const principal of [ctx('admin1','admin'),ctx('teacher1','teacher'),
    ctx('student1','student'),ctx('stranger','admin',false)]) {
    for(const path of paths) {
      await assertFails(getDoc(doc(principal.firestore(),path)));
      await assertFails(setDoc(doc(principal.firestore(),path),{status:'forged'}));
      await assertFails(deleteDoc(doc(principal.firestore(),path)));
    }
  }
});
test('no client role can read or alter protected department staff, ACL, enrollment or calendar',async()=>{
  const collections=['academy_department_records','academy_department_access',
    'academy_department_audit','academy_department_memberships',
    'academy_department_cohort_counters','academy_department_attendance',
    'academy_department_attendance_audit',
    'academy_department_backup_state','academy_external_events',
    'academy_external_bindings','academy_external_unique_records',
    'academy_external_source_approvals','academy_external_source_audit',
    'academy_external_identity_links','academy_external_identity_unique',
    'academy_external_identity_audit','academy_external_sync_state',
    'academy_external_sync_audit'];
  for(const collection of collections){
    const path=`institutions/school1/${collection}/record_1`;
    await env.withSecurityRulesDisabled(async trusted=>setDoc(doc(trusted.firestore(),path),
      {departmentId:'dept_1',studentUid:'student1',active:true}));
    for(const principal of [ctx('admin1','admin'),ctx('teacher1','teacher'),
      ctx('student1','student'),ctx('unverified','admin',false)]){
      await assertFails(getDoc(doc(principal.firestore(),path)));
      await assertFails(setDoc(doc(principal.firestore(),path),{active:false}));
      await assertFails(deleteDoc(doc(principal.firestore(),path)));
    }
  }
});
test('educational departments and tracks cannot be forged by direct client writes',async()=>{
  const records=[
    {recordId:'dept_1',institutionId:'school1',type:'department',
      parentId:'field_1',status:'published'},
    {recordId:'track_1',institutionId:'school1',type:'track',
      parentId:'spec_1',status:'published',entryRequirements:'أساسيات',
      learningOutcomes:['تنفيذ مشروع'],plannedHours:40},
    {recordId:'program_1',institutionId:'school1',type:'program',
      parentId:'track_1',status:'published',instructors:['مدرّس'],
      deliveryMode:'self_paced',completionPercent:80},
  ];
  await env.withSecurityRulesDisabled(async admin=>{
    for(const row of records) await setDoc(doc(admin.firestore(),
      `institutions/school1/academy_catalog/${row.recordId}`),row);
  });
  for(const row of records){
    const path=`institutions/school1/academy_catalog/${row.recordId}`;
    for(const principal of [ctx('admin1','admin'),ctx('teacher1','teacher'),
      ctx('student1','student')]) {
      await assertSucceeds(getDoc(doc(principal.firestore(),path)));
      await assertFails(setDoc(doc(principal.firestore(),path),{...row,status:'forged'}));
      await assertFails(deleteDoc(doc(principal.firestore(),path)));
    }
    await assertFails(getDoc(doc(env.authenticatedContext('outsider',
      {role:'admin',institutionId:'school2',email_verified:true}).firestore(),path)));
  }
});
test('students can browse published courses, but cannot inspect course drafts',async()=>{
  const base='institutions/school1/academy_catalog';
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),`${base}/course_published`),{
      recordId:'course_published',institutionId:'school1',type:'course',
      parentId:'program_1',status:'published',title:'مقدمة البرمجة'});
    await setDoc(doc(trusted.firestore(),`${base}/course_draft`),{
      recordId:'course_draft',institutionId:'school1',type:'course',
      parentId:'program_1',status:'draft',title:'مسودة البرمجة'});
  });
  const student=ctx('student1','student').firestore();
  const teacher=ctx('teacher1','teacher').firestore();
  await assertSucceeds(getDoc(doc(student,`${base}/course_published`)));
  await assertFails(getDoc(doc(student,`${base}/course_draft`)));
  await assertSucceeds(getDoc(doc(teacher,`${base}/course_draft`)));
  await assertFails(setDoc(doc(teacher,`${base}/course_published`),{status:'draft'}));
  await assertSucceeds(getDocs(query(collection(student,base),
    where('parentId','==','program_1'),where('type','==','course'),
    where('status','==','published'))));
  await assertFails(getDocs(query(collection(student,base),
    where('parentId','==','program_1'),where('type','==','course'))));
});
test('student lesson documents require verified callable even if published; authors cannot write directly',async()=>{
  const base='institutions/school1/academy_catalog';
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),`${base}/course_1`),{
      recordId:'course_1',institutionId:'school1',type:'course',status:'published',
      outlinePrivacy:'public',unitAccess:{}});
    for(const status of ['published','submitted','draft']){
      await setDoc(doc(trusted.firestore(),`${base}/lesson_${status}`),{
        recordId:`lesson_${status}`,institutionId:'school1',type:'lesson',
        parentId:'course_1',unitId:'unit_default',status,title:`درس ${status}`});
    }
  });
  const student=ctx('student1','student').firestore();
  const staff=ctx('teacher1','teacher').firestore();
  await assertFails(getDoc(doc(student,`${base}/lesson_published`)));
  await assertFails(getDoc(doc(student,`${base}/lesson_draft`)));
  await assertFails(getDoc(doc(student,`${base}/lesson_submitted`)));
  await assertSucceeds(getDoc(doc(staff,`${base}/lesson_draft`)));
  await assertFails(setDoc(doc(staff,`${base}/lesson_published`),{status:'draft'}));
  await assertFails(getDocs(query(collection(student,base),
    where('parentId','==','course_1'),where('type','==','lesson'),
    where('status','==','published'))));
  await assertFails(getDocs(query(collection(student,base),
    where('parentId','==','course_1'),where('type','==','lesson'))));
});

test('lesson attachment metadata requires verified membership and independent publication',async()=>{
  const assetId='a_0123456789ABCDEFGHIJKL';
  const base='institutions/school1/academy_lesson_assets';
  const lesson='institutions/school1/academy_catalog/lesson_asset';
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),
      'institutions/school1/academy_catalog/course_asset'),{
      recordId:'course_asset',institutionId:'school1',type:'course',
      status:'published',outlinePrivacy:'public',unitAccess:{}});
    await setDoc(doc(trusted.firestore(),lesson),{
      recordId:'lesson_asset',institutionId:'school1',
      type:'lesson',parentId:'course_asset',unitId:'unit_default',status:'published'});
    for(const [id,status] of [[assetId,'published'],
      ['a_ABCDEFGHIJKLMNOPQRSTUV','submitted']]) {
      await setDoc(doc(trusted.firestore(),`${base}/${id}`),{
        recordId:id,institutionId:'school1',lessonId:'lesson_asset',
        filename:'ملف.pdf',mimeType:'application/pdf',status});
    }
    await setDoc(doc(trusted.firestore(),
      'institutions/school1/academy_asset_audit/event_1'),{
      recordId:assetId,action:'approve'});
  });
  const published=`${base}/${assetId}`;
  const pending=`${base}/a_ABCDEFGHIJKLMNOPQRSTUV`;
  const learner=ctx('student1','student').firestore();
  const staff=ctx('teacher1','teacher').firestore();
  await assertFails(getDoc(doc(learner,published)));
  await assertFails(getDoc(doc(learner,pending)));
  await assertSucceeds(getDoc(doc(staff,pending)));
  await assertFails(setDoc(doc(staff,published),{status:'published'}));
  await assertFails(deleteDoc(doc(staff,published)));
  await assertFails(getDocs(query(collection(learner,base),
    where('lessonId','==','lesson_asset'),where('status','==','published'))));
  await assertFails(getDocs(query(collection(learner,base),
    where('lessonId','==','lesson_asset'))));
  await assertFails(getDoc(doc(learner,
    'institutions/school1/academy_asset_audit/event_1')));
  await assertSucceeds(getDoc(doc(ctx('admin1','admin').firestore(),
    'institutions/school1/academy_asset_audit/event_1')));
  const outsider=env.authenticatedContext('outsider',{
    email_verified:true,institutionId:'school2',role:'admin'});
  await assertFails(getDoc(doc(outsider.firestore(),published)));
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),lesson),{
      recordId:'lesson_asset',institutionId:'school1',
      type:'lesson',parentId:'course_asset',unitId:'unit_default',status:'draft'});
  });
  await assertFails(getDoc(doc(learner,published)));
});
test('no browser or phone client can forge a programme seat, application or admission audit',async()=>{
  const paths=[
    'institutions/school1/academy_program_admissions/program_1',
    'institutions/school1/academy_program_admissions/program_1/applications/student1',
    'institutions/school1/academy_program_admissions/program_1/audit/student1_r1',
    'institutions/school1/academy_program_admissions/program_1/applications/student1/messages/000000000001',
  ];
  for(const path of paths){
    await env.withSecurityRulesDisabled(async trusted =>
      setDoc(doc(trusted.firestore(),path),{institutionId:'school1',status:'admitted'}));
    for(const person of [ctx('student1','student'),ctx('teacher1','teacher'),
      ctx('admin1','admin'),ctx('visitor','student',false)]){
      await assertFails(getDoc(doc(person.firestore(),path)));
      await assertFails(setDoc(doc(person.firestore(),path),{status:'forged'}));
      await assertFails(deleteDoc(doc(person.firestore(),path)));
    }
  }
});

test('remote metadata cannot be hijacked or rewritten', async () => {
  const id = 'm_0123456789ABCDEFGHIJKL';
  const path = `users/student1/studio_media/${id}`;
  const metadata = {ownerUid:'student1',name:'lesson.mp4',mimeType:'video/mp4',
    size:1024,sha256:'a'.repeat(64),createdAt:serverTimestamp()};
  await assertSucceeds(setDoc(doc(ctx('student1','student').firestore(),path),metadata));
  await assertFails(setDoc(doc(ctx('student2','student').firestore(),path),metadata));
  await assertFails(setDoc(doc(ctx('student1','student').firestore(),path),
    {...metadata,name:'tampered.mp4'}));
});

test('cloud-backup revision must advance exactly once', async () => {
  const path = 'users/student1/backups/studio_design_v1';
  const template = {payload:'encrypted',schemaVersion:1,ownerUid:'student1',
    updatedAt:serverTimestamp()};
  await assertSucceeds(setDoc(doc(ctx('student1','student').firestore(),path),
    {...template, revision:1}));
  await assertFails(setDoc(doc(ctx('student1','student').firestore(),path),
    {...template,revision:1}));
  await assertSucceeds(setDoc(doc(ctx('student1','student').firestore(),path),
    {...template,revision:2}));
});

test('unverified accounts cannot view private backups and metrics',async()=>{
  const cloud='users/student1/backups/studio_design_v1';
  await assertFails(getDoc(doc(ctx('student1','student',false).firestore(),cloud)));
  await assertFails(getDoc(doc(ctx('student1','student',false).firestore(),
    'users/student1/studio_metrics/current')));
});

test('client cannot backdate or forge cloud backup timestamps',async()=>{
  const path='users/student1/backups/studio_design_v1';
  const data={payload:'encrypted',schemaVersion:1,ownerUid:'student1',revision:3};
  await assertFails(setDoc(doc(ctx('student1','student').firestore(),path),
    {...data,updatedAt:new Date('2020-01-01T00:00:00Z')}));
});

test('a shared design must carry server time and preserve owner',async()=>{
  const path='institutions/school1/studio_designs/time_1';
  const data={ownerUid:'teacher1',content:'{}',schemaVersion:1,
    updatedAt:serverTimestamp()};
  await assertSucceeds(setDoc(doc(ctx('teacher1','teacher').firestore(),path),data));
  await assertFails(setDoc(doc(ctx('teacher1','teacher').firestore(),path),
    {...data,updatedAt:new Date('2020-01-01T00:00:00Z')}));
  await assertFails(setDoc(doc(ctx('teacher2','teacher').firestore(),path),
    {...data,ownerUid:'teacher2'}));
});

// V6.25: practice answers cannot be enumerated through the client SDK.
test('practice assignment and student answers are callable-only for every role',async()=>{
  const types=['academy_training_assignments','academy_training_submissions',
    'academy_training_assignment_audit','academy_training_submission_audit'];
  for(const collectionName of types){
    const path=`institutions/school1/${collectionName}/private1`;
    await env.withSecurityRulesDisabled(async trusted=>setDoc(doc(trusted.firestore(),path),
      {assignmentId:'hw_private',studentUid:'student1',status:'submitted'}));
    for(const client of [ctx('student1','student'),ctx('student2','student'),
      ctx('teacher1','teacher'),ctx('admin1','admin')]){
      await assertFails(getDoc(doc(client.firestore(),path)));
      await assertFails(setDoc(doc(client.firestore(),path),{status:'published'}));
      await assertFails(deleteDoc(doc(client.firestore(),path)));
    }
  }
});

// V6.26: quiz answer keys and per-student practice scores are server-only.
test('practice quiz answers, attempts and audit are callable-only for every role',async()=>{
  const types=['academy_practice_quizzes','academy_practice_attempts',
    'academy_practice_quiz_audit','academy_practice_attempt_audit'];
  for(const collectionName of types){
    const path=`institutions/school1/${collectionName}/private1`;
    await env.withSecurityRulesDisabled(async trusted=>setDoc(doc(trusted.firestore(),path),
      {quizId:'qz_private',correctIndex:1,studentUid:'student1'}));
    for(const client of [ctx('student1','student'),ctx('student2','student'),
      ctx('teacher1','teacher'),ctx('admin1','admin')]){
      await assertFails(getDoc(doc(client.firestore(),path)));
      await assertFails(setDoc(doc(client.firestore(),path),{correctIndex:0}));
      await assertFails(deleteDoc(doc(client.firestore(),path)));
    }
  }
});

// V6.29: even approved internal lesson/course completion records stay
// behind audited App Check functions, not Firestore SDK reads or writes.
test('internal course completion and immutable receipts are callable-only',async()=>{
  const types=['academy_lesson_completions','academy_lesson_completion_audit',
    'academy_course_completions','academy_course_completion_audit'];
  for(const collectionName of types){
    const path=`institutions/school1/${collectionName}/private1`;
    await env.withSecurityRulesDisabled(async trusted=>setDoc(doc(trusted.firestore(),path),
      {institutionId:'school1',studentUid:'student1',status:'approved'}));
    for(const client of [ctx('student1','student'),ctx('student2','student'),
      ctx('teacher1','teacher'),ctx('admin1','admin')]){
      await assertFails(getDoc(doc(client.firestore(),path)));
      await assertFails(setDoc(doc(client.firestore(),path),{status:'forged'}));
      await assertFails(deleteDoc(doc(client.firestore(),path)));
    }
  }
});

test('unit change proposals are staff-readable and server-write-only', async()=>{
  const proposal='institutions/school1/academy_unit_change_requests/request_1';
  const audit='institutions/school1/academy_unit_change_audit/event_1';
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),proposal),{institutionId:'school1',
      recordId:'request_1',courseId:'course_1',status:'submitted'});
    await setDoc(doc(trusted.firestore(),audit),{institutionId:'school1',
      requestId:'request_1',action:'propose'});
  });
  for(const principal of [ctx('teacher1','teacher'),ctx('admin1','admin')]) {
    await assertSucceeds(getDoc(doc(principal.firestore(),proposal)));
    await assertFails(setDoc(doc(principal.firestore(),proposal),{status:'approved'}));
    await assertFails(deleteDoc(doc(principal.firestore(),proposal)));
  }
  await assertSucceeds(getDoc(doc(ctx('admin1','admin').firestore(),audit)));
  await assertFails(getDoc(doc(ctx('teacher1','teacher').firestore(),audit)));
  for(const principal of [ctx('student1','student'),ctx('unverified','admin',false),
    env.authenticatedContext('outsider',{role:'admin',institutionId:'school2',email_verified:true})]) {
    await assertFails(getDoc(doc(principal.firestore(),proposal)));
    await assertFails(getDoc(doc(principal.firestore(),audit)));
    await assertFails(setDoc(doc(principal.firestore(),proposal),{status:'forged'}));
  }
});


test('V6.35 lesson unit move requests and audit are exclusively server-owned',async()=>{
  const paths=[
    'institutions/school1/academy_unit_lesson_moves/move_1',
    'institutions/school1/academy_unit_lesson_move_audit/event_1',
  ];
  await env.withSecurityRulesDisabled(async trusted=>{
    for(const path of paths)await setDoc(doc(trusted.firestore(),path),
      {institutionId:'school1',courseId:'course_1',lessonId:'lesson_1'});
  });
  for(const principal of [ctx('student1','student'),ctx('teacher1','teacher'),
    ctx('admin1','admin'),ctx('outsider','admin',false)]){
    for(const path of paths){
      await assertFails(getDoc(doc(principal.firestore(),path)));
      await assertFails(setDoc(doc(principal.firestore(),path),{unitId:'fake'}));
      await assertFails(deleteDoc(doc(principal.firestore(),path)));
    }
  }
});

test('unit availability blocks student lesson/asset access and all client writes',async()=>{
  const {Timestamp}=require('firebase/firestore');
  const root='institutions/school1';
  const catalog=`${root}/academy_catalog`;
  const asset='a_0123456789ABCDEFGHIJKL';
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),`${catalog}/course_1`),{
      recordId:'course_1',institutionId:'school1',type:'course',
      status:'published',outlinePrivacy:'public',unitAccess:{},outline:[]});
    for(const [id,gate] of [
      ['lesson_hidden',{mode:'hidden'}],
      ['lesson_open',{mode:'open'}],
      ['lesson_future',{mode:'scheduled',
        openAt:Timestamp.fromDate(new Date('2030-01-01T00:00:00Z')),
        closeAt:Timestamp.fromDate(new Date('2030-02-01T00:00:00Z'))}],
    ]){
      await setDoc(doc(trusted.firestore(),`${catalog}/${id}`),{
        recordId:id,institutionId:'school1',type:'lesson',parentId:'course_1',
        status:'published',unitId:id,unitGate:gate});
    }
    await setDoc(doc(trusted.firestore(),`${root}/academy_lesson_assets/${asset}`),{
      recordId:asset,institutionId:'school1',lessonId:'lesson_hidden',status:'published'});
    await setDoc(doc(trusted.firestore(),`${root}/academy_unit_access_policies/test`),{
      mode:'hidden'});
  });
  const student=ctx('student1','student').firestore();
  const staff=ctx('teacher1','teacher').firestore();
  await assertFails(getDoc(doc(student,`${catalog}/lesson_open`)));
  await assertFails(getDoc(doc(student,`${catalog}/lesson_hidden`)));
  await assertFails(getDoc(doc(student,`${catalog}/lesson_future`)));
  await assertSucceeds(getDoc(doc(staff,`${catalog}/lesson_hidden`)));
  await assertFails(getDoc(doc(student,`${root}/academy_lesson_assets/${asset}`)));
  for(const name of ['academy_unit_access_policies','academy_unit_access_requests',
    'academy_unit_access_audit']){
    const path=`${root}/${name}/test`;
    await assertFails(getDoc(doc(student,path)));
    await assertFails(getDoc(doc(staff,path)));
    await assertFails(setDoc(doc(staff,path),{mode:'open'}));
  }
});

// V6.37 course-level visibility is authoritative even if lesson.unitGate is stale.
test('live course unit policy overrides stale lesson gate, private titles hidden from SDK',async()=>{
  const catalog='institutions/school1/academy_catalog';
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),`${catalog}/course_privacy`),{
      recordId:'course_privacy',institutionId:'school1',type:'course',
      status:'published',outlinePrivacy:'restricted',unitAccess:{
        locked:{mode:'hidden'},previous:{mode:'open',requiresPrevious:true,
          previousUnitId:'initial'}},outline:[
        {id:'initial',title:'الأولى',outcome:'تعلم',durationSeconds:10},
        {id:'locked',title:'عنوان سري',outcome:'تعلم',durationSeconds:10},
        {id:'previous',title:'الثالثة',outcome:'تعلم',durationSeconds:10}]});
    for(const unitId of ['locked','previous']){
      await setDoc(doc(trusted.firestore(),`${catalog}/lesson_${unitId}`),{
        recordId:`lesson_${unitId}`,institutionId:'school1',type:'lesson',
        status:'published',parentId:'course_privacy',unitId,unitGate:{mode:'open'}});
    }
  });
  const student=ctx('student1','student').firestore();
  const teacher=ctx('teacher1','teacher').firestore();
  await assertFails(getDoc(doc(student,`${catalog}/course_privacy`)));
  await assertFails(getDoc(doc(student,`${catalog}/lesson_locked`)));
  await assertFails(getDoc(doc(student,`${catalog}/lesson_previous`)));
  await assertSucceeds(getDoc(doc(teacher,`${catalog}/course_privacy`)));
  await assertSucceeds(getDoc(doc(teacher,`${catalog}/lesson_locked`)));
});
test('V6.40 governed weeks and receipts cannot be read, forged or deleted by any client role',async()=>{
  const root='institutions/school1';
  const paths=['academy_course_weeks/record_1',
    'academy_course_week_receipts/record_1_r1',
    'academy_week_change_requests/request_1',
    'academy_week_change_audit/event_1'];
  await env.withSecurityRulesDisabled(async admin=>{
    for(const path of paths)await setDoc(doc(admin.firestore(),`${root}/${path}`),
      {institutionId:'school1',courseId:'course_1',weekId:'week_1',revision:1});
  });
  for(const principal of [ctx('student1','student'),ctx('teacher1','teacher'),
    ctx('admin1','admin'),ctx('unverified','admin',false)]){
    for(const path of paths){
      const ref=doc(principal.firestore(),`${root}/${path}`);
      await assertFails(getDoc(ref));
      await assertFails(setDoc(ref,{status:'approved',revision:999}));
      await assertFails(deleteDoc(ref));
    }
  }
});

// V6.41: day-specific schedule plans must not be directly fetched or modified.
test('V6.41 schedules and their review receipts reject all client identities',async()=>{
  const root='institutions/school1';
  const paths=['academy_daily_schedules/schedule_1',
    'academy_daily_schedule_receipts/schedule_1_r1',
    'academy_daily_schedule_requests/request_1',
    'academy_daily_schedule_audit/event_1',
    'academy_schedule_resource_days/resource_1'];
  await env.withSecurityRulesDisabled(async admin=>{
    for(const path of paths)await setDoc(doc(admin.firestore(),`${root}/${path}`),
      {institutionId:'school1',courseId:'course_1',weekId:'week_1',revision:1});
  });
  for(const principal of [ctx('student1','student'),ctx('teacher1','teacher'),
    ctx('admin1','admin'),ctx('unverified','admin',false)]){
    for(const path of paths){
      const ref=doc(principal.firestore(),`${root}/${path}`);
      await assertFails(getDoc(ref));
      await assertFails(setDoc(ref,{status:'published',revision:999}));
      await assertFails(deleteDoc(ref));
    }
  }
});

test('calendar OAuth ciphertexts, external changes, FCM tokens and reminder queues are server-only',async()=>{
  const paths=[
    'academy_calendar_oauth_pending/state_001',
    'academy_calendar_push_jobs/job_001',
    'institutions/school1/academy_calendar_connections/account_001',
    'institutions/school1/academy_calendar_managed_events/link_001',
    'institutions/school1/academy_calendar_change_reviews/review_001',
    'institutions/school1/academy_calendar_sync_audit/audit_001',
    'institutions/school1/academy_calendar_push_devices/device_001',
    'institutions/school1/academy_calendar_push_subscriptions/sub_001',
  ];
  await env.withSecurityRulesDisabled(async admin=>{
    for(const path of paths)await setDoc(doc(admin.firestore(),path),{
      status:'active',cipher:'sensitive',token:'private-device-token'});
  });
  for(const principal of [ctx('student1','student'),ctx('teacher1','teacher'),
    ctx('admin1','admin'),ctx('stranger','admin',false)])for(const path of paths){
    const ref=doc(principal.firestore(),path);
    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref,{token:'forged'}));
    await assertFails(deleteDoc(ref));
  }
});

test('V6.41.4 lesson versions, restore audits, lesson gates, scans and JSON imports are callable-only',async()=>{
  const root='institutions/school1';
  const collections=['academy_lesson_versions','academy_lesson_restore_audit',
    'academy_lesson_portfolio_scans','academy_lesson_portfolio_scan_audit',
    'academy_lesson_gate_requests','academy_lesson_gate_audit',
    'academy_lesson_import_batches','academy_lesson_import_receipts'];
  await env.withSecurityRulesDisabled(async trusted=>{
    for(const collection of collections)await setDoc(doc(trusted.firestore(),
      `${root}/${collection}/protected_1`),{recordId:'protected_1',status:'private'});
  });
  for(const viewer of [ctx('student1','student'),ctx('teacher1','teacher'),
    ctx('admin1','admin'),ctx('outsider','admin',false)]){
    for(const collection of collections){
      const ref=doc(viewer.firestore(),`${root}/${collection}/protected_1`);
      await assertFails(getDoc(ref));
      await assertFails(setDoc(ref,{status:'approved',body:'forged'}));
      await assertFails(deleteDoc(ref));
    }
  }
});

test('competencies and immutable receipts are server-only for every role', async()=>{
  const paths=['institutions/school1/academy_competencies/skill_1',
    'institutions/school1/academy_competency_receipts/skill_1_r1',
    'institutions/school1/academy_competency_versions/skill_1_r1',
    'institutions/school1/academy_competency_rubric_assessments/ra_1',
    'institutions/school1/academy_competency_rubric_audit/ra_1_r1'];
  await env.withSecurityRulesDisabled(async admin=>{
    for(const path of paths)await setDoc(doc(admin.firestore(),path),{status:'published'});
  });
  for(const principal of [ctx('admin1','admin'),ctx('teacher1','teacher'),
    ctx('student1','student'),ctx('anonymous','admin',false)]){
    for(const path of paths){
      await assertFails(getDoc(doc(principal.firestore(),path)));
      await assertFails(setDoc(doc(principal.firestore(),path),{status:'forged'}));
      await assertFails(deleteDoc(doc(principal.firestore(),path)));
    }
  }
});

test('V6.49 performance evidence and archived cohort comparison remain callable-only',async()=>{
  const root='institutions/school1';
  const collections=['academy_competency_evidence',
    'academy_competency_evidence_quotas','academy_competency_evidence_audit','academy_competency_history',
    'academy_competency_history_audit'];
  await env.withSecurityRulesDisabled(async admin=>{
    for(const name of collections)await setDoc(doc(admin.firestore(),
      `${root}/${name}/protected_1`),{status:'approved',studentUid:'student1'});
  });
  for(const viewer of [ctx('student1','student'),ctx('teacher1','teacher'),
    ctx('admin1','admin'),ctx('outsider','admin',false)]){
    for(const name of collections){
      const record=doc(viewer.firestore(),`${root}/${name}/protected_1`);
      await assertFails(getDoc(record));
      await assertFails(setDoc(record,{status:'forged'}));
      await assertFails(deleteDoc(record));
    }
  }
});

test('backup write grants, history and policy bundles cannot be forged or read directly by clients',async()=>{
  const paths=['institutions/school1/academy_backup_write_grants/admin1','institutions/school1/academy_backup_write_grants/admin1/history/1','institutions/school1/academy_institution_policy_bundles/backup1'];
  await env.withSecurityRulesDisabled(async admin=>{for(const path of paths)await setDoc(doc(admin.firestore(),path),{active:true,revision:1});});
  const principals=[ctx('admin1','admin'),ctx('teacher1','teacher'),ctx('student1','student'),env.authenticatedContext('root1',{platformRoot:true,email_verified:true,role:'admin'})];
  for(const principal of principals){for(const path of paths){const ref=doc(principal.firestore(),path);await assertFails(getDoc(ref));await assertFails(setDoc(ref,{active:true,revision:99}));await assertFails(deleteDoc(ref));}}
});

test('V6.207 private messages are server-only for every role, even participants', async () => {
  const base = 'institutions/school1/academy_private_conversations/pm_' + 'a'.repeat(48);
  await env.withSecurityRulesDisabled(async (admin) => {
    await setDoc(doc(admin.firestore(), base),
      {institutionId:'school1', participants:['student1','teacher1'], seq:1});
    await setDoc(doc(admin.firestore(), base + '/messages/0000001'),
      {seq:1, fromUid:'teacher1', text:'مرحبا', createdAtMs:1});
    await setDoc(doc(admin.firestore(), 'institutions/school1/academy_private_inbox/student1/threads/x'),
      {unread:1});
  });
  for (const [uid, role] of [['student1','student'], ['teacher1','teacher'], ['admin1','admin']]) {
    const db = ctx(uid, role).firestore();
    await assertFails(getDoc(doc(db, base)));
    await assertFails(getDoc(doc(db, base + '/messages/0000001')));
    await assertFails(setDoc(doc(db, base + '/messages/0000002'), {seq:2, fromUid:uid, text:'x'}));
    await assertFails(getDoc(doc(db, 'institutions/school1/academy_private_inbox/student1/threads/x')));
    await assertFails(getDoc(doc(db, 'institutions/school1/academy_private_message_reports/r1')));
  }
});
