'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {setup,departmentId,examId} = require('../test/fixtures/exam_workflow.cjs');
const {examAuthoringJourney} = require('../test/fixtures/exam_authoring_journey.cjs');
const {saveExam,decideExam} = require('../functions/academy_exam_studio.cjs');
const host = process.env.FIRESTORE_EMULATOR_HOST;

test('Firestore emulator commits the bank-to-publication journey and exactly one concurrent approval for an overlapping sitting',
 {timeout:180000, skip:!host && 'Start the local Firestore emulator'}, async () => {
  assert.match(host,/^(?:127\.0\.0\.1|localhost|\[::1\]):[1-9]\d{0,4}$/);
  const {Firestore,FieldValue} = require('firebase-admin/firestore');
  const db = new Firestore({projectId:'demo-shca-rules',host,ssl:false});
  const tenant = 'exam_authoring_'+randomUUID().replaceAll('-','');
  const root = db.collection('institutions').doc(tenant);
  try {
    const stamp = () => FieldValue.serverTimestamp();
    const f = await setup({db,tenant,stamp,seed:(path,row)=>{
      assert.ok(path.startsWith(root.path+'/'));
      return db.doc(path).create(row);
    }});
    await examAuthoringJourney(f,stamp);
    const prev = (await root.collection('academy_examinations').doc(examId).get()).data();
    const fields = ['title','examKind','cohortId','courseId','resourceId','proctorUids','outcomeIds','questions','passPoints'];
    const payload = Object.fromEntries(fields.map(k=>[k,prev[k]]));
    const call = (fn,auth,extra) => fn({db,auth,getUser:f.getUser,serverTimestamp:stamp,
      input:{institutionId:tenant,departmentId,expectedActorUid:auth.uid,...extra}});
    for(const id of ['collision_one','collision_two']){
      await call(saveExam,f.people.teacher,{...payload,examId:id,startAt:'2026-11-24T06:00:00.000Z',
        endAt:'2026-11-24T07:00:00.000Z',expectedRevision:0});
      await call(decideExam,f.people.teacher,{examId:id,action:'submit',expectedRevision:1});
    }
    const results = await Promise.allSettled(['collision_one','collision_two'].map(id =>
      call(decideExam,f.people.reviewer,{examId:id,action:'approve',expectedRevision:2})));
    assert.deepEqual(results.map(r=>r.status).sort(),['fulfilled','rejected']);
    assert.match(results.find(r=>r.status==='rejected').reason.message,/schedule_conflict/);
  } finally {
    try { await db.recursiveDelete(root); } finally { await db.terminate(); }
  }
});
