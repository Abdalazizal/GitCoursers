'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {verifyCourseEnrollment}=require('../functions/academy_internal_course_link.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');

const institutionId='school_01',departmentId='dept_1';
const rootPath=`institutions/${institutionId}`;
const teacher={uid:'teacher_1',token:{email_verified:true,role:'teacher',institutionId}};
const admin={uid:'admin_1',token:{email_verified:true,role:'admin',institutionId}};
const courseContext={departmentId,cohortId:'cohort_1',trackId:'track_1'};
const row=(recordId,type,current)=>({schemaVersion:1,institutionId,departmentId,recordId,
  type,revision:3,workflowStatus:'approved',current:{...current,active:true}});
function fixture(){
  const docs=new Map();
  const put=(path,value)=>docs.set(`${rootPath}/${path}`,value);
  put('academy_catalog/dept_1',{institutionId,recordId:'dept_1',type:'department',
    status:'published',parentId:'field_1'});
  put('academy_catalog/spec_1',{institutionId,recordId:'spec_1',type:'discipline',
    status:'published',parentId:'field_1',departmentId});
  put('academy_catalog/track_1',{institutionId,recordId:'track_1',type:'track',
    status:'published',parentId:'spec_1'});
  const cohort=row('cohort_1','cohort',{termId:'term_1',specializationId:'spec_1',
    trackId:'track_1',capacityStudents:20});
  const term=row('term_1','term',{startDate:'2026-09-01',endDate:'2026-12-31'});
  const enrollment=row('enroll_1','enrollment',{studentUid:'student_1',cohortId:'cohort_1',
    enrolledOn:'2026-09-02',sourceReference:'formal-enrollment'});
  for(const entity of [cohort,term,enrollment]){
    put(`academy_department_records/${entity.recordId}`,entity);
    put(`academy_department_audit/${entity.recordId}_r3`,{
      institutionId,departmentId,recordId:entity.recordId,revision:3,
      digest:D.digestState(entity)});
  }
  put(`academy_department_memberships/${D.enrollmentKey(departmentId,'cohort_1','student_1')}`,
    {institutionId,departmentId,recordId:'enroll_1',cohortId:'cohort_1',
      studentUid:'student_1',active:true});
  for(const actor of [teacher,admin])put(`academy_department_access/${T.accessKey(departmentId,actor.uid)}`,
    {departmentId,userUid:actor.uid,active:true,rights:actor.uid==='admin_1'?
      ['view','approve']:['view','edit']});
  const db={collection:name=>ref(name)};
  const ref=path=>({path,id:path.split('/').at(-1),collection:name=>ref(`${path}/${name}`),
    doc:id=>ref(`${path}/${id}`)});
  const tx={get:async ref=>({exists:docs.has(ref.path),data:()=>structuredClone(docs.get(ref.path))})};
  return {docs,db,tx};
}
const run=async(f,actor=teacher,right='edit')=>verifyCourseEnrollment({
  tx:f.tx,root:f.db.collection('institutions').doc(institutionId),auth:actor,
  institutionId,courseContext,disciplineId:'spec_1',studentUid:'student_1',right});
test('course enrollment verifies approved institutional membership and edit/approval grants',async()=>{
  const f=fixture();
  assert.deepEqual(await run(f),{enrollmentRecordId:'enroll_1',enrollmentRevision:3,cohortRevision:3});
  assert.deepEqual(await run(f,admin,'approve'),await run(f));
});
test('rejects revoked access, another institution, unpublished course and unverified membership',async()=>{
  const f=fixture();
  await assert.rejects(run(f,{...teacher,token:{...teacher.token,institutionId:'school_02'}}),
    /permission_denied/);
  f.docs.get(`${rootPath}/academy_department_access/${T.accessKey(departmentId,teacher.uid)}`).active=false;
  await assert.rejects(run(f),/department_permission_denied/);
  f.docs.get(`${rootPath}/academy_department_access/${T.accessKey(departmentId,teacher.uid)}`).active=true;
  f.docs.get(`${rootPath}/academy_catalog/track_1`).status='draft';
  await assert.rejects(run(f),/course_not_published/);
  f.docs.get(`${rootPath}/academy_catalog/track_1`).status='published';
  f.docs.get(`${rootPath}/academy_department_memberships/${D.enrollmentKey(departmentId,'cohort_1','student_1')}`).active=false;
  await assert.rejects(run(f),/active_course_enrollment_required/);
});
test('rejects forged cohort revision or enrollment audit and wrong cohort track',async()=>{
  const f=fixture();
  f.docs.get(`${rootPath}/academy_department_records/cohort_1`).revision=4;
  await assert.rejects(run(f),/course_record_audit_failed/);
  f.docs.get(`${rootPath}/academy_department_records/cohort_1`).revision=3;
  f.docs.get(`${rootPath}/academy_department_records/enroll_1`).current.sourceReference='forged';
  await assert.rejects(run(f),/course_record_audit_failed/);
  f.docs.get(`${rootPath}/academy_department_records/enroll_1`).current.sourceReference='formal-enrollment';
  f.docs.get(`${rootPath}/academy_department_records/cohort_1`).current.trackId='track_2';
  await assert.rejects(run(f),/course_cohort_mismatch/);
});
test('a changed semester without corresponding audit is not accepted',async()=>{
  const f=fixture();
  f.docs.get(`${rootPath}/academy_department_records/term_1`).current.endDate='2027-01-01';
  await assert.rejects(run(f),/course_record_audit_failed/);
});
