'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {saveOfficialDraft,decideOfficial}=
  require('../functions/academy_internal_results_transaction.cjs');
const {assertApprovedProvenance,projectApproved,assertAuditChain}=
  require('../functions/academy_internal_results_logic.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const {FakeDB,base,teacher,admin,student,clock,source}=require('./helpers/official_result_fixture.cjs');
const save=(db,input=source,auth=teacher,user=student)=>
  saveOfficialDraft({db,input,auth,student:user,...clock});
const decide=(db,action,expectedRevision,auth=teacher,user=student)=>
  decideOfficial({db,input:{institutionId:'school_01',recordId:'exam_001',
    action,expectedRevision},auth,student:user,...clock});
async function approved(){
  const db=new FakeDB(); db.seedCourse();
  await save(db); await decide(db,'submit',1); await decide(db,'approve',2,admin);
  return db;
}
test('draft, submit, approval and audit are atomic; revision is persisted',async()=>{
  const db=await approved();
  assert.equal(db.record().workflowStatus,'approved');
  assert.equal(db.record().current.percent,87);
  assert.deepEqual([...db.docs.keys()].filter(k=>k.includes('/academy_official_audit/')).length,3);
  assert.equal(db.audit(3).actorUid,'admin_1');
  assert.equal(db.audit(3).approvedSnapshot.percent,87);
  assert.equal(assertApprovedProvenance({institutionId:'school_01',recordId:'exam_001',
    row:db.record(),audit:db.audit(3)}),true);
  assert.equal(assertAuditChain(db.record(),[db.audit(3),db.audit(1),db.audit(2)]).length,3);
});
test('a failed transaction leaves no draft or audit; invalid course blocks both',async()=>{
  const db=new FakeDB();db.seedCourse();db.abort=true;
  await assert.rejects(save(db),/atomic failure/);
  assert.equal(db.record(),undefined);
  assert.equal(db.audit(1),undefined);
  db.abort=false;
  db.docs.get(`${base}/academy_catalog/field_1`).status='draft';
  await assert.rejects(save(db),/field_not_published/);
  assert.equal(db.record(),undefined);
});
test('institution and student identity checked before writes',async()=>{
  const db=new FakeDB();db.seedCourse();
  await assert.rejects(save(db,{...source,institutionId:'school_02'}),/unverified_student/);
  await assert.rejects(save(db,source,teacher,{...student,
    customClaims:{...student.customClaims,institutionId:'school_02'}}),/unverified_student/);
  assert.equal(db.record(),undefined);
});
test('student membership is rechecked before final approval',async()=>{
  const db=new FakeDB();db.seedCourse();
  await save(db);await decide(db,'submit',1);
  await assert.rejects(decide(db,'approve',2,admin,{...student,disabled:true}),
    /unverified_student/);
  assert.equal(db.record().workflowStatus,'submitted');
  assert.equal(db.audit(3),undefined);
});
test('concurrent stale revision does not overwrite approved results or append audit',async()=>{
  const db=await approved();
  const correction={...source,mode:'correction',expectedRevision:3,percent:62,
    reason:'إعادة حساب نتيجة السؤال الثالث عند مراجعة المعلم'};
  await save(db,correction);
  await assert.rejects(save(db,correction),/revision_conflict/);
  assert.equal(db.audit(5),undefined);
  assert.equal(projectApproved(db.record()).percent,87);
  await decide(db,'submit',4);
  await assert.rejects(decide(db,'approve',4,admin),/revision_conflict/);
  assert.equal(db.record().current.percent,87);
  await decide(db,'approve',5,admin);
  assert.equal(db.record().current.percent,62);
  assert.equal(db.audit(3).approvedSnapshot.percent,87);
  assert.equal(db.audit(6).approvedSnapshot.percent,62);
  assert.equal(assertApprovedProvenance({institutionId:'school_01',recordId:'exam_001',
    row:db.record(),audit:db.audit(6)}),true);
});
test('revocation is audited and excluded without erasing original score',async()=>{
  const db=await approved();
  await save(db,{institutionId:'school_01',recordId:'exam_001',
    studentUid:'student_1',disciplineId:'spec_1',kind:'assessment',mode:'revoke',
    expectedRevision:3,reason:'سحب النتيجة بسبب خلل في التحقق من هوية الطالب'});
  await decide(db,'submit',4);
  await decide(db,'approve',5,admin);
  assert.equal(db.record().current.active,false);
  assert.equal(projectApproved(db.record()),null);
  assert.equal(db.record().current.percent,87);
  assert.equal(db.audit(6).action,'approve');
  assert.equal(db.audit(3).approvedSnapshot.active,true);
  assert.equal(db.audit(6).approvedSnapshot.active,false);
});
test('source catalog rechecked on final approval; previously approved data stays intact',async()=>{
  const db=await approved();
  await save(db,{...source,mode:'correction',expectedRevision:3,percent:92,
    reason:'تم تصحيح العلامة بعد مراجعة أوراق الإجابة'});
  await decide(db,'submit',4);
  db.docs.get(`${base}/academy_catalog/spec_1`).status='draft';
  await assert.rejects(decide(db,'approve',5,admin),/specialization_not_published/);
  assert.equal(db.record().current.percent,87);
  assert.equal(db.audit(6),undefined);
});
test('history preserves prior approved grades and refuses missing or modified events',async()=>{
  const db=await approved();
  await save(db,{...source,mode:'correction',expectedRevision:3,percent:69,
    reason:'تعديل الدرجات بعد إعادة فحص أوراق الاختبار'});
  await decide(db,'submit',4);
  await decide(db,'approve',5,admin);
  const all=Array.from({length:6},(_,i)=>db.audit(i+1));
  const ordered=assertAuditChain(db.record(),all);
  assert.equal(ordered[2].approvedSnapshot.percent,87);
  assert.equal(ordered[5].approvedSnapshot.percent,69);
  assert.equal(ordered[5].reason,'تعديل الدرجات بعد إعادة فحص أوراق الاختبار');
  assert.throws(()=>assertAuditChain(db.record(),all.slice(1)),/incomplete/);
  assert.throws(()=>assertAuditChain(db.record(),all.map((item,i)=>
    i===2?{...item,approvedSnapshot:{...item.approvedSnapshot,percent:100}}:item)),/tampered/);
});
test('official course assessment is accepted only against active audited cohort enrollment and approved separately',async()=>{
  const db=new FakeDB();db.seedCourse();
  const link={departmentId:'dept_1',cohortId:'cohort_1',trackId:'track_1'};
  const linked={...source,courseContext:link};
  await save(db,linked);
  assert.deepEqual(db.record().courseContext,link);
  await decide(db,'submit',1);
  await decide(db,'approve',2,admin);
  assert.deepEqual(db.record().current.courseContext,link);
  assert.deepEqual(db.record().current.courseVerification,{
    cohortRevision:3,enrollmentRevision:3,enrollmentRecordId:'enroll_1'});
  assert.equal(assertApprovedProvenance({institutionId:'school_01',recordId:'exam_001',
    row:db.record(),audit:db.audit(3)}),true);
  assert.deepEqual(projectApproved(db.record()).courseContext,link);
  assert.throws(()=>assertApprovedProvenance({institutionId:'school_01',recordId:'exam_001',
    row:{...db.record(),courseContext:{...link,trackId:'forged'}},audit:db.audit(3)}),/tampered/);
  await assert.rejects(save(db,{...linked,mode:'correction',expectedRevision:3,
    reason:'تعديل الدرجة في المقرر المسجل رسميًا',courseContext:{...link,cohortId:'cohort_2'}}),
    /immutable_course_identity/);
});
test('course approval denies membership withdrawn after draft; revocation still possible after withdrawal',async()=>{
  const db=new FakeDB();db.seedCourse();
  const link={departmentId:'dept_1',cohortId:'cohort_1',trackId:'track_1'};
  await save(db,{...source,courseContext:link});
  await decide(db,'submit',1);
  const membership=db.docs.get(`${base}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1','student_1')}`);
  membership.active=false;
  await assert.rejects(decide(db,'approve',2,admin),/active_course_enrollment_required/);
  assert.equal(db.record().workflowStatus,'submitted');
  membership.active=true;
  await decide(db,'approve',2,admin);
  membership.active=false;
  await save(db,{institutionId:'school_01',recordId:'exam_001',studentUid:'student_1',
    disciplineId:'spec_1',kind:'assessment',mode:'revoke',expectedRevision:3,
    reason:'سحب موثق بعد مراجعة قرار صحة الشهادة'});
  await decide(db,'submit',4);
  await decide(db,'approve',5,admin);
  assert.equal(db.record().current.active,false);
});
test('authorized revocation remains possible after student suspension and catalog unpublication',async()=>{
  const db=await approved();
  db.docs.get(`${base}/academy_catalog/spec_1`).status='draft';
  await save(db,{institutionId:'school_01',recordId:'exam_001',studentUid:'student_1',
    disciplineId:'spec_1',kind:'assessment',mode:'revoke',expectedRevision:3,
    reason:'قرار تصحيح إداري بسحب النتيجة السابقة'},teacher,null);
  await decide(db,'submit',4);
  await decide(db,'approve',5,admin,null);
  assert.equal(db.record().current.active,false);
  assert.equal(db.audit(6).approvedSnapshot.active,false);
});
test('course result uses different department grants for editing and final review',async()=>{
  const db=new FakeDB();db.seedCourse();
  const grant=(uid)=>db.docs.get(`${base}/academy_department_access/${T.accessKey('dept_1',uid)}`);
  const linked={...source,courseContext:{departmentId:'dept_1',cohortId:'cohort_1',trackId:'track_1'}};
  grant('teacher_1').active=false;
  await assert.rejects(save(db,linked),/department_permission_denied/);
  assert.equal(db.record(),undefined);
  grant('teacher_1').active=true;
  await save(db,linked);
  await decide(db,'submit',1);
  grant('admin_1').active=false;
  await assert.rejects(decide(db,'approve',2,admin),/department_permission_denied/);
  assert.equal(db.audit(3),undefined);
  grant('admin_1').active=true;
  await decide(db,'approve',2,admin);
  assert.equal(db.record().workflowStatus,'approved');
});
