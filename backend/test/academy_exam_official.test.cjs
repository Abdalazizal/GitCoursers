'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createHash}=require('node:crypto');
const {officialId,prepareOfficial,reviewOfficial}=require('../functions/academy_exam_official.cjs');
const {assertApprovedProvenance,assertAuditChain,projectApproved}=require('../functions/academy_internal_results_logic.cjs');
const {saveOfficialDraft,decideOfficial}=require('../functions/academy_internal_results_transaction.cjs');
const {enrollmentKey}=require('../functions/academy_department_enterprise_logic.cjs');
const {FakeDB,base,teacher,admin,student,clock,source}=require('./helpers/official_result_fixture.cjs');

const {studentUid,disciplineId,institutionId,courseContext}=source;
const exam={institutionId,examId:'midterm_01',departmentId:courseContext.departmentId,
  cohortId:courseContext.cohortId,courseId:courseContext.trackId,status:'approved'};
const recordId=officialId(exam.examId,studentUid);
const path=base+'/academy_official_results/'+recordId;
const auditPath=revision=>base+'/academy_official_audit/'+recordId+'_r'+revision;
function fixture(){const db=new FakeDB();db.seedCourse();return db;}
async function transact(db,fn,fields){
  return db.runTransaction(async tx=>{
    const plan=await fn({tx,root:db.doc(base),exam,studentUid,student,at:clock.now(),...fields});
    plan.write();
    return {recordId:plan.recordId,revision:plan.revision};
  });
}
const prepare=(db,fields={})=>transact(db,prepareOfficial,{auth:teacher,disciplineId,
  expectedOfficialRevision:0,grade:{percent:42,passed:false},...fields});
const review=(db,fields={})=>transact(db,reviewOfficial,{auth:admin,action:'approve',
  expectedOfficialRevision:2,marked:{percent:42,passed:false,markerUid:teacher.uid,
    disciplineId,mode:'initial'},...fields});
function reorder(value) {
  if(!value || typeof value!=='object' || value instanceof Date)return value;
  return Object.fromEntries(Object.keys(value).sort().map(k=>[k,reorder(value[k])]));
}

test('official exam documents submit once and publish only after independent review',async()=>{
  const db=fixture();
  assert.deepEqual(await prepare(db),{recordId,revision:2});
  assert.equal(projectApproved(db.docs.get(path)),null);
  assert.equal(db.docs.get(auditPath(1)).action,'save');
  assert.equal(db.docs.get(auditPath(2)).action,'submit');
  await assert.rejects(prepare(db),/revision_conflict/);
  for(const action of ['approve','reject']){
    await assert.rejects(review(db,{action,auth:{...admin,uid:teacher.uid}}),/separation_of_duties/);
  }
  assert.deepEqual(await review(db),{recordId,revision:3});
  const row=reorder(db.docs.get(path));
  assert.equal(projectApproved(row).percent,42);
  assert.equal(projectApproved(row).result,'failed');
  assert.deepEqual(row.courseContext,courseContext);
  assert.equal(assertAuditChain(row,[1,2,3].map(n=>reorder(db.docs.get(auditPath(n))))).length,3);
  assert.ok(assertApprovedProvenance({institutionId,recordId,row,audit:reorder(db.docs.get(auditPath(3)))}));
});

test('approval binds the pending official payload to the audited attempt and submission receipt',async()=>{
  const db=fixture();await prepare(db);
  const submitted=db.docs.get(path);
  const original=structuredClone(submitted);
  const cases=[
    row=>row.pending.record.percent=100,
    row=>row.pending.record.result='passed',
    row=>row.pending.record.sourceRecordId='other',
    row=>row.lastEditorUid='another_teacher',
    row=>row.pending.mode='revoke',
    row=>row.pending.courseContext={...courseContext,trackId:'other'},
  ];
  for(const change of cases){
    const row=structuredClone(original);
    change(row);
    db.docs.set(path,row);
    await assert.rejects(review(db),/exam_mark_evidence_mismatch/);
    assert.equal(db.docs.has(auditPath(3)),false);
  }
  db.docs.set(path,original);
  await assert.rejects(review(db,{marked:null}),/exam_mark_evidence_mismatch/);
  db.docs.delete(auditPath(2));
  await assert.rejects(review(db),/exam_mark_evidence_mismatch/);
});
test('withdrawn membership or deactivated student blocks publication without partial writes',async()=>{
  const db=fixture();
  await prepare(db);
  await assert.rejects(review(db,{student:{...student,disabled:true}}),/unverified_student/);
  const key=enrollmentKey(exam.departmentId,exam.cohortId,studentUid);
  db.docs.get(base+'/academy_department_memberships/'+key).active=false;
  await assert.rejects(review(db),/active_course_enrollment_required/);
  assert.equal(db.docs.get(path).current,null);
  assert.equal(db.docs.has(auditPath(3)),false);
});

test('rejected or interrupted correction keeps approved score and audit until new independent approval',async()=>{
  const db=fixture();await prepare(db);await review(db);
  const correction={expectedOfficialRevision:3,grade:{percent:64,passed:true},reason:'rechecked original answer sheet'};
  await prepare(db,correction);
  assert.equal(projectApproved(db.docs.get(path)).percent,42);
  await review(db,{expectedOfficialRevision:5,action:'reject'});
  assert.equal(projectApproved(db.docs.get(path)).percent,42);
  await prepare(db,{...correction,expectedOfficialRevision:6});
  const finalReview={expectedOfficialRevision:8,marked:{percent:64,passed:true,
    markerUid:teacher.uid,disciplineId,mode:'correction'}};
  db.abort=true;
  await assert.rejects(review(db,finalReview),/atomic failure/);
  assert.equal(db.docs.has(auditPath(9)),false);
  db.abort=false;
  await review(db,finalReview);
  assert.equal(db.docs.get(auditPath(3)).approvedSnapshot.percent,42);
  assert.equal(db.docs.get(auditPath(9)).approvedSnapshot.percent,64);
});

test('generic official APIs cannot stage, change, or approve an exam result or reserve its source',async()=>{
  const db=fixture();
  const saveManual=(input)=>saveOfficialDraft({db,auth:teacher,input,student,...clock});
  await assert.rejects(saveManual({...source,recordId}),/exam_workflow_required/);
  await assert.rejects(saveManual({...source,recordId:'arbitrary',
    sourceReference:' academy-exam:midterm_01'}),/exam_workflow_required/);
  await prepare(db);
  await assert.rejects(decideOfficial({db,auth:admin,input:{institutionId,recordId,action:'approve',
    expectedRevision:2},student,...clock}),/exam_workflow_required/);
  assert.equal(db.docs.get(path).current,null);
  assert.notEqual(officialId('a_b','c'),officialId('a','b_c'));
});

test('manual assessment needs a verified course; a legacy submitted grade must be linked before approval',async()=>{
  const db=fixture();
  const {courseContext:ignored,...unlinked}=source;
  const save=(input)=>saveOfficialDraft({db,auth:teacher,input,student,...clock});
  const decide=(action,expectedRevision)=>decideOfficial({db,auth:action==='submit'?teacher:admin,
    input:{institutionId,recordId:source.recordId,action,expectedRevision},student,...clock});
  await assert.rejects(save(unlinked),/active_course_enrollment_required/);
  await save(source);
  await decide('submit',1);
  delete db.record().courseContext; // Serialized V6.09 submitted record, prior to mandatory binding.
  await assert.rejects(decide('approve',2),/active_course_enrollment_required/);
  await decide('reject',2);
  await save({...source,expectedRevision:3});
  await decide('submit',4);
  await decide('approve',5);
  assert.equal(db.record().current.courseVerification.enrollmentRecordId,'enroll_1');
});

test('V6.09 published unlinked grade stays available while its first linked correction is pending',async()=>{
  const db=fixture();
  const save=(input)=>saveOfficialDraft({db,auth:teacher,input,student,...clock});
  const decide=(action,expectedRevision)=>decideOfficial({db,auth:action==='submit'?teacher:admin,
    input:{institutionId,recordId:source.recordId,action,expectedRevision},student,...clock});
  await save(source);await decide('submit',1);await decide('approve',2);
  const row=db.record();
  delete row.courseContext;
  delete row.current.courseContext;
  delete row.current.courseVerification;
  const legacyAudit=db.audit(3);
  legacyAudit.approvedSnapshot=structuredClone(row.current);
  delete legacyAudit.digestVersion;
  legacyAudit.digest=createHash('sha256').update(JSON.stringify(row.current)).digest('hex');
  const oldSnapshot=reorder(legacyAudit.approvedSnapshot);
  db.docs.set(base+'/academy_official_audit/'+source.recordId+'_r3',{...legacyAudit,approvedSnapshot:oldSnapshot});
  await save({...source,mode:'correction',expectedRevision:3,percent:90,reason:'verified original record and course'});
  assert.equal(db.record().courseContext,undefined);
  assert.deepEqual(db.record().pending.courseContext,courseContext);
  assert.ok(assertApprovedProvenance({institutionId,recordId:source.recordId,row:db.record(),audit:db.audit(3)}));
  assert.equal(projectApproved(db.record()).percent,87);
  await decide('submit',4);
  await decide('approve',5);
  assert.equal(db.record().current.percent,90);
  assert.deepEqual(db.record().current.courseContext,courseContext);
  assert.equal(assertAuditChain(db.record(),[1,2,3,4,5,6].map(n=>reorder(db.audit(n)))).length,6);
});

test('exam results in the general register remain scoped to the active department grant',async()=>{
  const {setup,people,departmentId,institutionId,root:base}=require('./fixtures/exam_workflow.cjs');
  const {officialReadScope}=require('../functions/academy_internal_results_transaction.cjs');
  const {accessKey}=require('../functions/academy_department_enterprise_transaction.cjs');
  const f=await setup();
  const root=f.db.collection('institutions').doc(institutionId);
  const record={institutionId,examId:'exam_algebra',lastEditorUid:people.teacher.uid,
    courseContext:{departmentId}};
  const read=auth=>f.db.runTransaction(tx=>officialReadScope(tx,root,auth)(record));
  assert.equal(await read(people.reviewer),true);
  assert.equal(await read(people.teacher),true);
  assert.equal(await read(people.rechecker),false);
  const path=base+'/academy_department_access/'+accessKey(departmentId,people.reviewer.uid);
  f.db.put(path,{...f.db.rows.get(path),active:false});
  assert.equal(await read(people.reviewer),false);
});
