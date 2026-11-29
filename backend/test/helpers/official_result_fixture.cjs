'use strict';
const D=require('../../functions/academy_department_enterprise_logic.cjs');
const T=require('../../functions/academy_department_enterprise_transaction.cjs');
const teacher={uid:'teacher_1',token:{email_verified:true,role:'teacher',institutionId:'school_01'}};
const admin={uid:'admin_1',token:{email_verified:true,role:'admin',institutionId:'school_01'}};
const student={uid:'student_1',disabled:false,emailVerified:true,
  customClaims:{role:'student',institutionId:'school_01'}};
const source={institutionId:'school_01',recordId:'exam_001',studentUid:'student_1',
  disciplineId:'spec_1',kind:'assessment',percent:87,result:'passed',
  courseContext:{departmentId:'dept_1',cohortId:'cohort_1',trackId:'track_1'},
  sourceReference:'exam-2026-nov-unit1',expectedRevision:0,mode:'initial'};
const base='institutions/school_01';
class FakeDB {
  constructor() {this.docs=new Map();this.abort=false;}
  doc(path){return {path,collection:name=>this.collection(`${path}/${name}`)};}
  collection(path){return {doc:id=>this.doc(`${path}/${id}`)};}
  seed(status='published') {
    this.docs.set(`${base}/academy_catalog/field_1`,
      {recordId:'field_1',institutionId:'school_01',type:'field',status:'published'});
    this.docs.set(`${base}/academy_catalog/spec_1`,
      {recordId:'spec_1',institutionId:'school_01',type:'discipline',status,parentId:'field_1'});
  }
  seedCourse(){
    this.seed();
    const courseRoot=`${base}/academy_catalog/`;
    this.docs.get(`${courseRoot}spec_1`).departmentId='dept_1';
    this.docs.set(`${courseRoot}dept_1`,{recordId:'dept_1',institutionId:'school_01',
      type:'department',status:'published',parentId:'field_1'});
    this.docs.set(`${courseRoot}track_1`,{recordId:'track_1',institutionId:'school_01',
      type:'track',status:'published',parentId:'spec_1'});
    const add=(recordId,type,current)=>{
      const row={institutionId:'school_01',departmentId:'dept_1',recordId,
        type,revision:3,workflowStatus:'approved',current:{...current,active:true}};
      this.docs.set(`${base}/academy_department_records/${recordId}`,row);
      this.docs.set(`${base}/academy_department_audit/${recordId}_r3`,{
        institutionId:'school_01',departmentId:'dept_1',recordId,revision:3,
        digest:D.digestState(row)});
    };
    add('term_1','term',{startDate:'2026-09-01',endDate:'2026-12-31'});
    add('cohort_1','cohort',{termId:'term_1',specializationId:'spec_1',
      trackId:'track_1'});
    add('enroll_1','enrollment',{studentUid:'student_1',cohortId:'cohort_1',
      enrolledOn:'2026-09-02'});
    this.docs.set(`${base}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1','student_1')}`,
      {departmentId:'dept_1',cohortId:'cohort_1',studentUid:'student_1',
        recordId:'enroll_1',active:true});
    for(const [uid,rights] of [['teacher_1',['view','edit']],['admin_1',['view','approve']]])
      this.docs.set(`${base}/academy_department_access/${T.accessKey('dept_1',uid)}`,
        {departmentId:'dept_1',userUid:uid,rights,active:true});
  }
  async runTransaction(callback){
    const pending=[];
    const tx={
      get:async ref=>this.docs.has(ref.path)
        ? {exists:true,data:()=>structuredClone(this.docs.get(ref.path))}:{exists:false},
      set:(ref,value)=>pending.push({op:'set',path:ref.path,value}),
      create:(ref,value)=>pending.push({op:'create',path:ref.path,value}),
    };
    const result=await callback(tx);
    if(this.abort)throw new Error('simulated atomic failure');
    for(const write of pending) if(write.op==='create' && this.docs.has(write.path))
      throw new Error('duplicate audit');
    for(const write of pending) this.docs.set(write.path,write.value);
    return result;
  }
  record(){return this.docs.get(`${base}/academy_official_results/exam_001`);}
  audit(revision){return this.docs.get(`${base}/academy_official_audit/exam_001_r${revision}`);}
}
const clock={serverTimestamp:()=>'<server timestamp>',now:()=> '2026-11-19T11:00:00.000Z'};
module.exports={FakeDB,base,teacher,admin,student,clock,source};
