'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {planDraft,planDecision,assertOfficialActor,assertStudent,
  assertApprovedProvenance,projectApproved,makeAudit}=
  require('../functions/academy_internal_results_logic.cjs');
const {buildVerifiedAcademyReport}=
  require('../functions/academy_verified_evidence.cjs');

const teacher={uid:'teacher_1',token:{email_verified:true,role:'teacher',institutionId:'school_01'}};
const admin={uid:'admin_1',token:{email_verified:true,role:'admin',institutionId:'school_01'}};
const otherAdmin={uid:'admin_2',token:{email_verified:true,role:'admin',institutionId:'school_01'}};
const student={uid:'student_1',disabled:false,emailVerified:true,
  customClaims:{role:'student',institutionId:'school_01'}};
const source={institutionId:'school_01',recordId:'exam_001',studentUid:'student_1',
  disciplineId:'spec_1',kind:'assessment',percent:87,result:'passed',
  courseContext:{departmentId:'dept_1',cohortId:'cohort_1',trackId:'track_1'},
  sourceReference:'exam-2026-nov-unit1',expectedRevision:0,mode:'initial'};
const verifiedCourse={enrollmentRecordId:'enroll_1',enrollmentRevision:3,cohortRevision:3};
const timestamp='2026-11-19T11:00:00.000Z';
function prepare() {
  let result=planDraft(teacher,source,null,'field_1');
  result=planDecision(teacher,{action:'submit',expectedRevision:1},result,timestamp);
  result=planDecision(admin,{action:'approve',expectedRevision:2},result,timestamp,verifiedCourse);
  return result;
}
test('verified teacher can draft; a different admin approves after submission',()=>{
  const draft=planDraft(teacher,source,null,'field_1');
  assert.equal(draft.revision,1);
  assert.equal(draft.workflowStatus,'draft');
  assert.equal(projectApproved(draft),null);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},draft,timestamp);
  assert.equal(projectApproved(submitted),null);
  assert.throws(()=>planDecision(teacher,{action:'approve',expectedRevision:2},submitted,timestamp),/permission_denied/);
  assert.throws(()=>planDecision({...admin,uid:'teacher_1'},{action:'approve',expectedRevision:2},submitted,timestamp),/separation_of_duties/);
  const approved=planDecision(admin,{action:'approve',expectedRevision:2},submitted,timestamp,verifiedCourse);
  assert.equal(approved.workflowStatus,'approved');
  assert.equal(approved.current.percent,87);
  assert.equal(approved.current.approvedBy,'admin_1');
  assert.ok(projectApproved(approved));
});
test('invalid identities, roles, and student institution are denied',()=>{
  for(const auth of [null,{...teacher,token:{...teacher.token,email_verified:false}},
    {...teacher,token:{...teacher.token,institutionId:'school_02'}},
    {...teacher,token:{...teacher.token,role:'student'}}]) {
    assert.throws(()=>assertOfficialActor(auth,'school_01','edit'));
  }
  for(const item of [{...student,disabled:true},
    {...student,emailVerified:false},
    {...student,customClaims:{...student.customClaims,role:'admin'}},
    {...student,customClaims:{...student.customClaims,institutionId:'school_02'}}]) {
    assert.throws(()=>assertStudent(item,'student_1','school_01'));
  }
  assert.equal(assertStudent(student,'student_1','school_01'),'student_1');
});
test('correction requires a reason, revision match, and a second approver',()=>{
  const initial=prepare();
  const correction={...source,mode:'correction',expectedRevision:3,percent:62,
    result:'passed',reason:'إعادة تصحيح السؤال الثالث بعد مراجعة النموذج'};
  assert.throws(()=>planDraft(teacher,{...correction,reason:'ok'},initial,'field_1'),/reason/);
  assert.throws(()=>planDraft(teacher,{...correction,expectedRevision:2},initial,'field_1'),/revision_conflict/);
  assert.throws(()=>planDraft(teacher,{...correction,studentUid:'student_2'},initial,'field_1'),/immutable_identity/);
  const draft=planDraft(teacher,correction,initial,'field_1');
  assert.equal(draft.current.percent,87);
  assert.equal(projectApproved(draft).percent,87);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:4},draft,timestamp);
  assert.equal(projectApproved(submitted).percent,87);
  const approved=planDecision(otherAdmin,{action:'approve',expectedRevision:5},submitted,timestamp,verifiedCourse);
  assert.equal(projectApproved(approved).percent,62);
  assert.equal(approved.current.mode,'correction');
});
test('revocation removes active evidence, preserves old facts, and requires independent approval',()=>{
  const initial=prepare();
  const revoke=planDraft(teacher,{institutionId:'school_01',recordId:'exam_001',
    expectedRevision:3,studentUid:'student_1',disciplineId:'spec_1',
    kind:'assessment',mode:'revoke',reason:'إلغاء النتيجة بسبب خطأ في التحقق من الهوية'},initial,'field_1');
  assert.equal(projectApproved(revoke).percent,87);
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:4},revoke,timestamp);
  const done=planDecision(admin,{action:'approve',expectedRevision:5},submitted,timestamp);
  assert.equal(done.current.active,false);
  assert.equal(projectApproved(done),null);
  assert.equal(done.current.percent,87);
  assert.throws(()=>planDraft(teacher,{...source,mode:'correction',expectedRevision:6,
    reason:'no'},done,'field_1'),/revoked/);
});
test('approval audit detects score tampering and mismatched reviewer or revision',()=>{
  const approved=prepare();
  const audit=makeAudit({action:'approve',actorUid:'admin_1',before:null,
    after:approved,at:timestamp});
  assert.equal(assertApprovedProvenance({institutionId:'school_01',recordId:'exam_001',
    row:approved,audit}),true);
  assert.throws(()=>assertApprovedProvenance({institutionId:'school_01',recordId:'exam_001',
    row:{...approved,current:{...approved.current,percent:98}},audit}),/tampered/);
  assert.throws(()=>assertApprovedProvenance({institutionId:'school_01',recordId:'exam_001',
    row:approved,audit:{...audit,actorUid:'other'}}),/tampered/);
});
test('only approved active internal records enter institution report and small cohorts are suppressed',()=>{
  const reportRows=[];
  for(let n=0;n<5;n++) {
    const input={...source,recordId:`exam_${n}`,studentUid:`student_${n}`};
    const draft=planDraft(teacher,input,null,'field_1');
    const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},draft,timestamp);
    if(n===0) {
      assert.equal(projectApproved(submitted),null);
      continue;
    }
    reportRows.push(projectApproved(planDecision(admin,{action:'approve',expectedRevision:2},submitted,timestamp,verifiedCourse)));
  }
  const catalog=[{recordId:'field_1',type:'field',status:'published',title:'العلوم'},
    {recordId:'spec_1',type:'discipline',status:'published',parentId:'field_1',title:'فيزياء'}];
  const suppressed=buildVerifiedAcademyReport({institutionId:'school_01',catalog,evidence:reportRows});
  assert.equal(suppressed.specializations[0].status,'suppressed');
  const fifth=planDraft(teacher,{...source,recordId:'exam_5',studentUid:'student_5'},null,'field_1');
  const fifthSubmitted=planDecision(teacher,{action:'submit',expectedRevision:1},fifth,timestamp);
  reportRows.push(projectApproved(planDecision(admin,{action:'approve',expectedRevision:2},fifthSubmitted,timestamp,verifiedCourse)));
  const published=buildVerifiedAcademyReport({institutionId:'school_01',catalog,evidence:reportRows});
  assert.equal(published.specializations[0].metrics.assessments,5);
  assert.equal(published.specializations[0].metrics.averageScore,87);
  assert.ok(!JSON.stringify(published).includes('student_5'));
});
test('validation rejects extra untrusted fields, invalid score and forged states',()=>{
  for(const input of [{...source,approvedBy:'admin_1'},
    {...source,percent:102},{...source,sourceReference:' '},
    {...source,kind:'achievement',percent:80},
    {...source,mode:'correction'},{...source,result:'maybe'}]) {
    assert.throws(()=>planDraft(teacher,input,null,'field_1'));
  }
  const achievement={institutionId:'school_01',recordId:'ach_001',studentUid:'student_1',
    disciplineId:'spec_1',kind:'achievement',status:'completed',
    completedAt:'2026-11-19T10:00:00Z',sourceReference:'attendance-session-123',
    expectedRevision:0,mode:'initial'};
  const draft=planDraft(teacher,achievement,null,'field_1');
  assert.equal(draft.pending.record.status,'completed');
  assert.throws(()=>planDraft(teacher,{...achievement,completedAt:'2026-02-31T10:00:00Z'},null,'field_1'));
});
test('course binding is all-or-none, immutable, and requires a verified enrollment at approval',()=>{
  const link={departmentId:'dept_1',cohortId:'cohort_1',trackId:'track_1'};
  assert.throws(()=>planDraft(teacher,{...source,courseContext:{departmentId:'dept_1'}},null,'field_1'),
    /invalid_course_context/);
  assert.throws(()=>planDraft(teacher,{...source,courseVerification:{enrollmentRevision:3}},null,
    'field_1'),/invalid_result_payload/);
  const draft=planDraft(teacher,{...source,courseContext:link},null,'field_1');
  const submitted=planDecision(teacher,{action:'submit',expectedRevision:1},draft,timestamp);
  assert.throws(()=>planDecision(admin,{action:'approve',expectedRevision:2},submitted,
    timestamp),/course_enrollment_not_verified/);
  const verification={enrollmentRecordId:'enroll_1',enrollmentRevision:3,cohortRevision:3};
  const approved=planDecision(admin,{action:'approve',expectedRevision:2},submitted,
    timestamp,verification);
  assert.deepEqual(approved.current.courseVerification,verification);
  assert.equal(projectApproved(approved).courseContext.trackId,'track_1');
  const correction=planDraft(teacher,{...source,expectedRevision:3,
    mode:'correction',reason:'إعادة فحص ورقة الطالب'},approved,'field_1');
  assert.deepEqual(correction.courseContext,link);
  assert.throws(()=>planDraft(teacher,{...source,expectedRevision:3,
    mode:'correction',reason:'إعادة فحص ورقة الطالب',
    courseContext:{...link,trackId:'track_2'}},approved,'field_1'),
  /immutable_course_identity/);
});
