'use strict';
const assert = require('node:assert/strict');
const {departmentId, examId: originalExam} = require('./exam_workflow.cjs');
const {runExamQuestionBank} = require('../../functions/academy_exam_question_bank.cjs');
const {runExamStudio, saveExam, decideExam} = require('../../functions/academy_exam_studio.cjs');
const {runExamDesk} = require('../../functions/academy_exam_lifecycle.cjs');
const {runExamDirectory} = require('../../functions/academy_exam_directory.cjs');

async function examAuthoringJourney(f, serverTimestamp = f.now) {
  const {teacher, reviewer, student} = f.people;
  const institutionId = teacher.token.institutionId;
  const ctx = {db:f.db, getUser:f.getUser, now:f.now, serverTimestamp};
  const examId = 'authored_exam';
  const staff = (fn,auth,fields) => fn({...ctx,auth,input:{institutionId,departmentId,expectedActorUid:auth.uid,...fields}});
  const desk = (auth,action,fields = {}) => runExamDesk({...ctx,auth,input:{examId,institutionId,expectedActorUid:auth.uid,action,...fields}});
  const discover = () => runExamDirectory({...ctx,auth:student,input:{institutionId,action:'exams',cohortId:'cohort_1'}});
  const question = {id:'essay_one',kind:'essay',stem:'اشرح العلاقة بين المعطيات والنتيجة.',
    rubric:'ثلاث درجات لتحديد المعطيات وسبع درجات لصحة التعليل.',points:10,outcomeIds:['reasoning']};
  const saved = await staff(runExamQuestionBank,teacher,{action:'save',question,expectedRevision:0});
  const picked = await staff(runExamQuestionBank,teacher,{action:'pick',rows:[{questionId:question.id,expectedRevision:saved.revision}]});
  const draft = {examId,title:'اختبار الاستدلال',examKind:'final',cohortId:'cohort_1',courseId:'track_1',
    resourceId:'room_1',proctorUids:[teacher.uid],startAt:'2026-11-17T06:00:00.000Z',endAt:'2026-11-17T07:00:00.000Z',
    outcomeIds:['reasoning'],questions:picked.items.map(i => i.question),passPoints:6};
  const definition = await staff(saveExam,teacher,{...draft,expectedRevision:0});
  assert.equal(definition.status,'draft');
  const changedQuestion = {...question,stem:'نص منقّح لورقة مستقبلية'};
  await staff(runExamQuestionBank,teacher,{action:'save',question:changedQuestion,expectedRevision:1});
  await staff(runExamQuestionBank,teacher,{action:'archive',questionId:question.id,expectedRevision:2});
  const stored = await staff(runExamStudio,teacher,{action:'get',examId});
  assert.equal(stored.exam.questions[0].stem,question.stem);
  assert.ok(!(await discover()).items.some(e=>e.id===examId));
  const preview = await staff(runExamStudio,teacher,{action:'preview',exam:{...draft,institutionId,departmentId}});
  assert.equal(preview.maxPoints,10);
  assert.deepEqual(preview.coverage.outcomes,[{outcomeId:"reasoning",questionCount:1,points:10}]);
  assert.ok(preview.conflicts.some(c=>c.examId===originalExam && c.sharedProctor && c.sharedResource));
  const sent = await staff(decideExam,teacher,{examId,action:'submit',expectedRevision:1});
  assert.equal(sent.status,'submitted');
  await assert.rejects(()=>staff(decideExam,reviewer,{examId,action:'approve',expectedRevision:2}),/schedule_conflict/);
  assert.ok(!(await discover()).items.some(e=>e.id===examId));
  await staff(decideExam,reviewer,{examId:originalExam,action:'cancel',expectedRevision:3,reason:'إلغاء الموعد التجريبي الأول قبل بدء أي محاولة'});
  const approved = await staff(decideExam,reviewer,{examId,action:'approve',expectedRevision:2});
  assert.equal(approved.status,'approved');
  const directory = await discover();
  assert.ok(directory.items.some(e=>e.id===examId && e.title===draft.title));
  assert.equal((await desk(student,'view')).exam.questions.length,0);
  await desk(student,'start');
  const attempt = await desk(student,'view');
  assert.equal(attempt.exam.questions[0].stem,question.stem);
  assert.ok(!Object.hasOwn(attempt.exam.questions[0],'rubric'));
  assert.ok(!JSON.stringify(attempt).includes(question.rubric));
  await desk(student,'submit',{answers:{essay_one:'حددت المعطيات ثم تحققت من النتيجة.'},expectedRevision:1});
  await desk(teacher,'mark',{rows:[{studentUid:student.uid,expectedRevision:2,marks:{essay_one:8}}]});
  assert.equal((await desk(student,'view')).attempt.official,null);
  await desk(reviewer,'approve',{studentUid:student.uid,expectedRevision:3});
  const published = (await desk(student,'view')).attempt.official;
  assert.equal(published.percent,80);
  assert.equal(published.passed,true);
  return {bankQuestionId:question.id,selectedBankRevision:saved.revision,bankStatusAfterSelection:'archived',
    publishedQuestionStem:attempt.exam.questions[0].stem,
    previewConflicts:preview.conflicts,definitionStatus:approved.status,
    definitionRevision:approved.revision,studentUid:student.uid,studentSeesRubric:false,
    officialRevision:published.revision,officialPercent:published.percent};
}

module.exports = {examAuthoringJourney};
