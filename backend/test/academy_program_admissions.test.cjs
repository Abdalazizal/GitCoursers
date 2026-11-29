'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const L=require('../functions/academy_program_admissions_logic.cjs');
const {runProgramAdmissions}=require('../functions/academy_program_admissions_transaction.cjs');
const {saveCatalogDraft}=require('../functions/academy_workflow_transaction.cjs');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const institutionId='school_01';
const prefix=`institutions/${institutionId}`;
const identities={};
for(const [uid,role] of [['student_1','student'],['student_2','student'],
  ['student_3','student'],['teacher_1','teacher'],['admin_1','admin'],
  ['admin_2','admin']]){
  identities[uid]={uid,disabled:false,emailVerified:true,
    customClaims:{institutionId,role}};
}
const auth=uid=>({uid,token:{role:identities[uid].customClaims.role,
  institutionId,email_verified:true}});

class FakeDB {
  constructor(){this.docs=new Map();this.auto=0;this.abort=false;this.turn=Promise.resolve();}
  collection(path){return this.query(path,[]);}
  query(path,filters=[],ordering=false,cursor=null,max=Number.MAX_SAFE_INTEGER,direction='asc'){
    return {path,filters,ordering,cursor,max,direction,query:true,
      doc:id=>this.doc(`${path}/${id||`auto_${++this.auto}`}`),
      where:(k,op,v)=>{assert.equal(op,'==');return this.query(path,[...filters,[k,v]],ordering,cursor,max,direction);},
      orderBy:(field,dir='asc')=>{assert.ok(['__name__','requestedOn'].includes(field));
        return this.query(path,filters,field,cursor,max,dir);},
      startAfter:id=>this.query(path,filters,ordering,id,max,direction),
      limit:n=>this.query(path,filters,ordering,cursor,n,direction)};
  }
  doc(path){return {path,id:path.split('/').at(-1),
    collection:name=>this.collection(`${path}/${name}`)};}
  put(path,row){this.docs.set(path,structuredClone(row));}
  get(path){return this.docs.get(path);}
  async runTransaction(callback){
    const run=this.turn.then(async()=>{
      const writes=[];
      const tx={
        get:async ref=>{
          if(!ref.query){const row=this.docs.get(ref.path);
            return {exists:row!==undefined,data:()=>row?structuredClone(row):undefined};}
          const entries=[...this.docs.entries()].filter(([key,row])=>
            key.startsWith(ref.path+'/')&&
            !key.slice(ref.path.length+1).includes('/')&&
            ref.filters.every(([k,v])=>row[k]===v))
            .sort(([a,x],[b,y])=>{
              const primary=ref.ordering==='requestedOn'?
                String(x.requestedOn||'').localeCompare(String(y.requestedOn||'')):0;
              const delta=primary||a.localeCompare(b);
              return ref.direction==='desc'?-delta:delta;
            })
            .filter(([key])=>!ref.cursor||
              (ref.direction==='desc'?key.split('/').at(-1)<ref.cursor:
                key.split('/').at(-1)>ref.cursor))
            .slice(0,ref.max);
          const docs=entries.map(([key,row])=>({id:key.split('/').at(-1),
            data:()=>structuredClone(row)}));
          return {docs,size:docs.length};
        },
        create:(ref,row)=>writes.push({type:'create',path:ref.path,row}),
        set:(ref,row)=>writes.push({type:'set',path:ref.path,row}),
        update:(ref,row)=>writes.push({type:'update',path:ref.path,row}),
      };
      const outcome=await callback(tx);
      if(this.abort)throw new Error('simulated_transaction_abort');
      for(const w of writes){
        if(w.type==='create'&&this.docs.has(w.path))throw new Error('duplicate_create');
        if(w.type==='update'&&!this.docs.has(w.path))throw new Error('missing_update');
      }
      for(const w of writes){const prior=this.docs.get(w.path);
        this.put(w.path,w.type==='update'?{...prior,...w.row}:w.row);}
      return outcome;
    });
    this.turn=run.catch(()=>{});return run;
  }
}
function fixture(capacity=1){
  const db=new FakeDB();
  const common={institutionId,status:'published',revision:3};
  db.put(`${prefix}/academy_catalog/field_1`,{...common,recordId:'field_1',type:'field'});
  db.put(`${prefix}/academy_catalog/dept_1`,{...common,recordId:'dept_1',type:'department',parentId:'field_1'});
  db.put(`${prefix}/academy_catalog/spec_1`,{...common,recordId:'spec_1',type:'discipline',
    departmentId:'dept_1',parentId:'field_1'});
  for(const uid of ['teacher_1','admin_1','admin_2'])db.put(
    `${prefix}/academy_department_access/${T.accessKey('dept_1',uid)}`,
    {departmentId:'dept_1',userUid:uid,active:true,
      rights:uid.startsWith('admin')?['view','approve','enroll']:['view','edit']});
  db.put(`${prefix}/academy_catalog/track_1`,{...common,recordId:'track_1',type:'track',parentId:'spec_1'});
  db.put(`${prefix}/academy_catalog/program_1`,{...common,recordId:'program_1',type:'program',
    parentId:'track_1',title:'برنامج تطبيقات',description:'تدريب عملي',
    instructors:['أحمد'],deliveryMode:'blended',startDate:'2026-12-01',
    endDate:'2027-01-31',enrollmentDeadline:'2026-11-30',
    seatCapacity:capacity,completionPercent:80});
  const run=(uid,action,fields={},date='2026-11-20')=>runProgramAdmissions({
    db,auth:auth(uid),input:{institutionId,action,expectedActorUid:uid,...fields},
    getUser:async id=>identities[id],now:()=>new Date(`${date}T12:00:00Z`),
    serverTimestamp:()=>'<server-time>',
  });
  const app=uid=>db.get(`${prefix}/academy_program_admissions/program_1/applications/${uid}`);
  const counts=()=>db.get(`${prefix}/academy_program_admissions/program_1`);
  return {db,run,app,counts};
}
const forProgram={programId:'program_1'};
test('student submits once; an admin must admit before a seat is counted',async()=>{
  const f=fixture();
  assert.deepEqual(await f.run('student_1','apply',forProgram),
    {status:'pending',revision:1,unchanged:false});
  assert.deepEqual(await f.run('student_1','apply',forProgram),
    {status:'pending',revision:1,unchanged:true});
  assert.equal(f.counts().activeCount,1);
  assert.equal(f.counts().admittedCount,0);
  assert.equal((await f.run('student_1','my',forProgram)).application.status,'pending');
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  assert.equal(f.app('student_1').status,'admitted');
  assert.equal((await f.run('teacher_1','stats',forProgram)).admitted,1);
  const own=await f.run('student_1','my',forProgram);
  assert.equal(own.application.revision,2);
});
test('full programme puts the next student on waitlist; cancellation frees and promotion consumes one seat',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  assert.equal((await f.run('student_2','apply',forProgram)).status,'waitlisted');
  assert.deepEqual(await f.run('teacher_1','stats',forProgram),
    {active:2,admitted:1,waitlisted:1,pending:0});
  await assert.rejects(f.run('admin_1','admit',
    {...forProgram,studentUid:'student_2',expectedRevision:1}),/program_capacity_exceeded/);
  await f.run('student_1','cancel',{...forProgram,expectedRevision:2});
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_2',expectedRevision:1});
  assert.deepEqual(await f.run('admin_1','stats',forProgram),
    {active:1,admitted:1,waitlisted:0,pending:0});
  assert.equal(f.app('student_1').status,'cancelled');
  assert.equal(f.app('student_2').status,'admitted');
});
test('simultaneous approval requests cannot overbook a single remaining seat',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('student_2','apply',forProgram);
  const results=await Promise.all([
    f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1}),
    f.run('admin_1','admit',{...forProgram,studentUid:'student_2',expectedRevision:1}),
  ]);
  assert.deepEqual(results.map(x=>x.status),['admitted','waitlisted']);
  assert.equal(f.counts().admittedCount,1);
  assert.equal(f.counts().waitlistedCount,1);
});
test('reject and revoke require a reason and release correct capacity',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await assert.rejects(f.run('admin_1','reject',
    {...forProgram,studentUid:'student_1',expectedRevision:1,reason:'x'}),/reason_required/);
  await f.run('admin_1','reject',{...forProgram,studentUid:'student_1',
    expectedRevision:1,reason:'معايير القبول غير مستوفاة'});
  assert.equal(f.counts().activeCount,0);
  await f.run('student_1','apply',{...forProgram,expectedRevision:2});
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:3});
  await f.run('admin_1','revoke',{...forProgram,studentUid:'student_1',
    expectedRevision:4,reason:'سحب القبول بسبب مخالفة الشروط'});
  assert.equal(f.counts().admittedCount,0);
  assert.equal(f.app('student_1').status,'revoked');
});
test('old revisions, duplicate actions, and application auditing reject replay or tampering',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await assert.rejects(f.run('student_1','cancel',{...forProgram,expectedRevision:2}),/revision_conflict/);
  await f.run('student_1','cancel',{...forProgram,expectedRevision:1});
  await assert.rejects(f.run('student_1','apply',forProgram),/revision_conflict/);
  await f.run('student_1','apply',{...forProgram,expectedRevision:2});
  f.app('student_1').status='admitted';
  await assert.rejects(f.run('student_1','my',forProgram),/program_application_integrity_failed/);
  await assert.rejects(f.run('admin_1','admit',
    {...forProgram,studentUid:'student_1',expectedRevision:3}),/program_application_integrity_failed/);
});
test('students cannot approve or enumerate roster, teachers only see summary, and stale identities are denied',async()=>{
  const f=fixture();
  await assert.rejects(f.run('student_1','admit',
    {...forProgram,studentUid:'student_1',expectedRevision:1}),/permission_denied/);
  await assert.rejects(f.run('teacher_1','roster',forProgram),/permission_denied/);
  await assert.rejects(f.run('student_1','stats',forProgram),/permission_denied/);
  await assert.rejects(f.run('student_1','my',{...forProgram,studentUid:'student_2'}),/invalid_program_request/);
  identities.student_1.disabled=true;
  await assert.rejects(f.run('student_1','apply',forProgram),/permission_denied/);
  identities.student_1.disabled=false;
});
test('applications close at their UTC enrollment deadline and react to revoked ancestors',async()=>{
  const f=fixture();
  await assert.rejects(f.run('student_1','apply',forProgram,'2026-12-01'),/program_enrollment_closed/);
  f.db.get(`${prefix}/academy_catalog/track_1`).status='draft';
  await assert.rejects(f.run('student_1','apply',forProgram),/parent_not_published/);
  f.db.get(`${prefix}/academy_catalog/track_1`).status='published';
  f.db.get(`${prefix}/academy_catalog/program_1`).seatCapacity=null;
  await assert.rejects(f.run('student_1','apply',forProgram),/program_capacity_not_configured/);
});
test('directory uses stable pagination and never exposes unpublished program drafts',async()=>{
  const f=fixture();
  for(let i=0;i<27;i++){
    const id=`draft_${String(i).padStart(2,'0')}`;
    f.db.put(`${prefix}/academy_catalog/${id}`,{institutionId,recordId:id,
      type:'program',status:'draft',title:id});
  }
  const first=await f.run('student_1','directory');
  assert.deepEqual(first.items.map(p=>p.id),['program_1']);
  assert.equal(first.nextCursor,null);
  assert.equal(first.items[0].remainingSeats,1);
  await f.run('student_1','apply',forProgram);
  const roster=await f.run('admin_1','roster',forProgram);
  assert.equal(roster.items.length,1);
  assert.equal(roster.items[0].studentUid,'student_1');
});
test('transactions roll back application, counter and audit if commit fails',async()=>{
  const f=fixture();f.db.abort=true;
  await assert.rejects(f.run('student_1','apply',forProgram),/simulated_transaction_abort/);
  assert.equal(f.app('student_1'),undefined);
  assert.equal(f.counts(),undefined);
  assert.equal([...f.db.docs.keys()].some(k=>k.includes('/audit/')),false);
});
test('a published programme with pending or admitted applications cannot be edited into draft',async()=>{
  const f=fixture();await f.run('student_1','apply',forProgram);
  const input={institutionId,recordId:'program_1',type:'program',parentId:'track_1',
    title:'برنامج تطبيقات مطور',instructors:['أحمد'],deliveryMode:'blended',
    startDate:'2026-12-01',endDate:'2027-01-31',enrollmentDeadline:'2026-11-30',
    seatCapacity:1,completionPercent:80,expectedRevision:3};
  await assert.rejects(saveCatalogDraft({db:f.db,auth:auth('teacher_1'),input,
    serverTimestamp:()=>'<server-time>'}),/program_has_active_applications/);
  assert.equal(f.db.get(`${prefix}/academy_catalog/program_1`).status,'published');
});
test('independent role and counter validation reject malformed inputs',()=>{
  assert.throws(()=>L.assertRequest({institutionId,action:'apply',programId:'bad/id'}),/invalid_identifier/);
  assert.throws(()=>L.counter({schemaVersion:1,programId:'p',institutionId,
    activeCount:1,admittedCount:2,waitlistedCount:0},'p',institutionId),/integrity/);
  assert.throws(()=>L.assertRequest({institutionId,action:'apply',programId:'program_1',
    expectedActorUid:'student_2',adminOverride:true}),/invalid_program_request/);
});
test('a retry after the registration deadline returns the previously stored request',async()=>{
  const f=fixture();await f.run('student_1','apply',forProgram);
  assert.deepEqual(await f.run('student_1','apply',forProgram,'2027-01-01'),
    {status:'pending',revision:1,unchanged:true});
});
test('disabled students cannot be admitted and published applications remain cancellable',async()=>{
  const f=fixture();await f.run('student_1','apply',forProgram);
  identities.student_1.disabled=true;
  await assert.rejects(f.run('admin_1','admit',
    {...forProgram,studentUid:'student_1',expectedRevision:1}),/unverified_program_student/);
  identities.student_1.disabled=false;
  f.db.get(`${prefix}/academy_catalog/program_1`).status='draft';
  await f.run('student_1','cancel',{...forProgram,expectedRevision:1});
  assert.equal(f.counts().activeCount,0);
});
test('expired roles and altered roster application audits are blocked',async()=>{
  const f=fixture();await f.run('student_1','apply',forProgram);
  identities.admin_1.customClaims.role='teacher';
  await assert.rejects(f.run('admin_1','roster',forProgram),/permission_denied/);
  identities.admin_1.customClaims.role='admin';
  f.app('student_1').studentUid='student_2';
  await assert.rejects(f.run('admin_1','roster',forProgram),/program_application_integrity_failed/);
});
test('capacity below admitted count is exposed as integrity failure, never hidden',async()=>{
  const f=fixture();await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  f.db.get(`${prefix}/academy_catalog/program_1`).seatCapacity=0;
  await assert.rejects(f.run('teacher_1','directory'),/program_capacity_integrity_failed/);
});
test('directory hides programmes whose academic ancestor was withdrawn',async()=>{
  const f=fixture();
  assert.equal((await f.run('student_1','directory')).items.length,1);
  f.db.get(`${prefix}/academy_catalog/spec_1`).status='draft';
  assert.deepEqual((await f.run('student_1','directory')).items,[]);
});

test('V6.15: day-priority waitlist cannot be bypassed by a direct approval',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  await f.run('student_3','apply',forProgram);
  await f.run('student_2','apply',forProgram);
  await f.run('student_1','cancel',{...forProgram,expectedRevision:2});
  const preview=await f.run('admin_1','queue',forProgram);
  assert.equal(preview.policy,'utc-day-then-uid');
  assert.equal(preview.candidate.studentUid,'student_2');
  assert.equal(preview.remainingSeats,1);
  await assert.rejects(f.run('admin_1','admit',
    {...forProgram,studentUid:'student_3',expectedRevision:1}),
    /program_waitlist_priority_required/);
  await assert.rejects(f.run('admin_1','promoteNext',
    {...forProgram,studentUid:'student_3',expectedRevision:1}),
    /program_queue_changed/);
  const result=await f.run('admin_1','promoteNext',
    {...forProgram,studentUid:'student_2',expectedRevision:1});
  assert.equal(result.status,'admitted');
  assert.equal(f.counts().admittedCount,1);
  assert.equal(f.counts().waitlistedCount,1);
  assert.equal((await f.run('admin_1','queue',forProgram)).candidate.studentUid,
    'student_3');
});

test('V6.15: queue enforces request day before the stable UID tie-breaker',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  await f.run('student_3','apply',forProgram,'2026-11-20');
  await f.run('student_2','apply',forProgram,'2026-11-21');
  await f.run('student_1','cancel',{...forProgram,expectedRevision:2});
  assert.equal((await f.run('admin_1','queue',forProgram)).candidate.studentUid,'student_3');
});

test('V6.15: rejected first waitlist entry makes the next eligible',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  await f.run('student_2','apply',forProgram);
  await f.run('student_3','apply',forProgram);
  await f.run('student_1','cancel',{...forProgram,expectedRevision:2});
  await f.run('admin_1','reject',{...forProgram,studentUid:'student_2',
    expectedRevision:1,reason:'استبعاد الطلب بناء على طلب مكتوب'});
  assert.equal((await f.run('admin_1','queue',forProgram)).candidate.studentUid,'student_3');
  await f.run('admin_1','promoteNext',
    {...forProgram,studentUid:'student_3',expectedRevision:1});
  assert.equal(f.app('student_3').status,'admitted');
});

test('V6.15: in-app inbox receives each transition, is private, and read receipt is idempotent',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  const inbox=await f.run('student_1','messages',forProgram);
  assert.deepEqual(inbox.items.map(item=>item.revision),[2,1]);
  assert.deepEqual(inbox.items.map(item=>item.status),['admitted','pending']);
  assert.equal(inbox.items[0].read,false);
  assert.equal((await f.run('student_2','messages',forProgram)).items.length,0);
  await assert.rejects(f.run('teacher_1','messages',forProgram),/permission_denied/);
  await assert.rejects(f.run('admin_1','markRead',
    {...forProgram,messageId:'000000000002'}),/permission_denied/);
  assert.deepEqual(await f.run('student_1','markRead',
    {...forProgram,messageId:'000000000002'}),{read:true,unchanged:false});
  assert.deepEqual(await f.run('student_1','markRead',
    {...forProgram,messageId:'000000000002'}),{read:true,unchanged:true});
  assert.deepEqual((await f.run('student_1','messages',forProgram)).items.map(i=>i.read),[true,false]);
  await assert.rejects(f.run('student_2','markRead',
    {...forProgram,messageId:'000000000002'}),/program_message_not_found/);
});

test('V6.15: stale queue previews, wrong roles and invalid message IDs are rejected',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  await f.run('student_2','apply',forProgram);
  await assert.rejects(f.run('student_1','queue',forProgram),/permission_denied/);
  await assert.rejects(f.run('teacher_1','promoteNext',
    {...forProgram,studentUid:'student_2',expectedRevision:1}),/permission_denied/);
  await assert.rejects(f.run('student_1','markRead',
    {...forProgram,messageId:'../../../audit'}),/invalid_message_id/);
  await f.run('student_1','cancel',{...forProgram,expectedRevision:2});
  await f.run('student_2','cancel',{...forProgram,expectedRevision:1});
  await assert.rejects(f.run('admin_1','promoteNext',
    {...forProgram,studentUid:'student_2',expectedRevision:1}),
    /program_queue_changed|revision_conflict/);
  assert.equal((await f.run('admin_1','queue',forProgram)).candidate,null);
});

test('V6.15: an aborted transaction never leaves a phantom inbox message',async()=>{
  const f=fixture();f.db.abort=true;
  await assert.rejects(f.run('student_1','apply',forProgram),/simulated_transaction_abort/);
  assert.equal([...f.db.docs.keys()].some(key=>key.includes('/messages/')),false);
});

test('V6.15: strict policy prevents pending applicant from skipping a waitlisted student',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  await f.run('student_2','apply',forProgram);
  await f.run('student_1','cancel',{...forProgram,expectedRevision:2});
  await f.run('student_3','apply',forProgram);
  assert.equal(f.app('student_3').status,'pending');
  await assert.rejects(f.run('admin_1','admit',
    {...forProgram,studentUid:'student_3',expectedRevision:1}),
    /program_waitlist_priority_required/);
});

test('V6.15: two simultaneous promotions cannot create a duplicate seat or duplicate receipt',async()=>{
  const f=fixture();
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  await f.run('student_2','apply',forProgram);
  await f.run('student_1','cancel',{...forProgram,expectedRevision:2});
  const attempted=await Promise.allSettled([
    f.run('admin_1','promoteNext',
      {...forProgram,studentUid:'student_2',expectedRevision:1}),
    f.run('admin_1','promoteNext',
      {...forProgram,studentUid:'student_2',expectedRevision:1}),
  ]);
  assert.equal(attempted.filter(x=>x.status==='fulfilled').length,1);
  assert.equal(attempted.filter(x=>x.status==='rejected').length,1);
  assert.equal(f.counts().admittedCount,1);
  assert.equal(f.app('student_2').revision,2);
  assert.equal([...f.db.docs.keys()].filter(path=>
    path.endsWith('/applications/student_2/messages/000000000002')).length,1);
});

test('V6.15: notification cursor loads next older page without duplication',async()=>{
  const f=fixture();
  for(let i=0;i<14;i++){
    await f.run('student_1','apply',{...forProgram,
      ...(i?{expectedRevision:f.app('student_1').revision}:{})});
    await f.run('student_1','cancel',{...forProgram,
      expectedRevision:f.app('student_1').revision});
  }
  const first=await f.run('student_1','messages',forProgram);
  assert.equal(first.items.length,25);
  assert.equal(first.items[0].revision,28);
  assert.equal(first.items.at(-1).revision,4);
  assert.ok(first.nextCursor);
  const second=await f.run('student_1','messages',
    {...forProgram,cursor:first.nextCursor});
  assert.deepEqual(second.items.map(x=>x.revision),[3,2,1]);
  assert.equal(second.nextCursor,null);
});


// V6.16: seed an independent, previously approved department enrollment. The
// program admission endpoint must NEVER create these records on its own.
function seedAcademicEnrollment(f,{studentUid='student_1',trackId='track_1',
  cohortId='cohort_1',enrollmentId='enroll_1',title='شعبة تطبيقات'}={}){
  const departmentId='dept_1';
  const row=(id,type,current)=>({schemaVersion:1,institutionId,departmentId,
    recordId:id,type,revision:3,workflowStatus:'approved',current:{...current,active:true}});
  const records=[
    row('term_1','term',{startDate:'2026-09-01',endDate:'2027-02-28'}),
    row(cohortId,'cohort',{title,termId:'term_1',specializationId:'spec_1',
      trackId,capacityStudents:20}),
    row(enrollmentId,'enrollment',{studentUid,cohortId,
      enrolledOn:'2026-11-10',sourceReference:'internal-approved-record'}),
  ];
  for(const record of records){
    f.db.put(`${prefix}/academy_department_records/${record.recordId}`,record);
    f.db.put(`${prefix}/academy_department_audit/${record.recordId}_r3`,{
      institutionId,departmentId,recordId:record.recordId,
      revision:3,digest:D.digestState(record)});
  }
  f.db.put(`${prefix}/academy_department_memberships/${D.enrollmentKey(
    departmentId,cohortId,studentUid)}`,{
      institutionId,departmentId,studentUid,recordId:enrollmentId,
      cohortId,active:true});
}
async function admitFirst(f,uid='student_1'){
  await f.run(uid,'apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:uid,expectedRevision:1});
}
test('V6.16: internal academic membership is verified only after a separate approved enrollment',async()=>{
  const f=fixture();await admitFirst(f);
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/active_course_enrollment_required/);
  seedAcademicEnrollment(f);
  const student=await f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'});
  assert.deepEqual(student,{verified:true,programId:'program_1',cohortId:'cohort_1',
    admissionRevision:2,enrollmentRecordId:'enroll_1',enrollmentRevision:3,
    cohortRevision:3,provenance:'approved_internal_department_enrollment',readOnly:true});
  const admin=await f.run('admin_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1',studentUid:'student_1',expectedRevision:2});
  assert.deepEqual(admin,student);
  assert.equal([...f.db.docs.keys()].filter(k=>k.includes('registration_links')).length,0);
});
test('V6.16: pending, waitlisted and revoked programme admissions cannot obtain verified academic status',async()=>{
  const f=fixture();seedAcademicEnrollment(f);
  await f.run('student_1','apply',forProgram);
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/program_admission_required/);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  await f.run('admin_1','revoke',{...forProgram,studentUid:'student_1',
    expectedRevision:2,reason:'سحب القبول بقرار إداري معتمد'});
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/program_admission_required/);
});
test('V6.16: a false cohort, revoked membership or tampered approved audit is refused',async()=>{
  const f=fixture();await admitFirst(f);seedAcademicEnrollment(f);
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_other'}),/active_course_enrollment_required/);
  const key=D.enrollmentKey('dept_1','cohort_1','student_1');
  f.db.get(`${prefix}/academy_department_memberships/${key}`).active=false;
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/active_course_enrollment_required/);
  f.db.get(`${prefix}/academy_department_memberships/${key}`).active=true;
  f.db.get(`${prefix}/academy_department_records/enroll_1`).current.sourceReference='tampered';
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/course_record_audit_failed/);
});
test('V6.16: unrelated cohorts cannot be linked to a published programme',async()=>{
  const f=fixture();await admitFirst(f);seedAcademicEnrollment(f,{trackId:'track_other'});
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/course_cohort_mismatch/);
});
test('V6.16: student cannot enumerate others and admin needs independent department approval right',async()=>{
  const f=fixture();await admitFirst(f);seedAcademicEnrollment(f);
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1',studentUid:'student_2'}),/permission_denied/);
  await assert.rejects(f.run('teacher_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/permission_denied/);
  await assert.rejects(f.run('admin_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1',studentUid:'student_1',expectedRevision:1}),
    /revision_conflict/);
  const grant=f.db.get(`${prefix}/academy_department_access/${T.accessKey('dept_1','admin_1')}`);
  grant.rights=['view'];
  await assert.rejects(f.run('admin_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1',studentUid:'student_1',expectedRevision:2}),
    /department_permission_denied/);
});
test('V6.16: teachers require an active department view grant for programme aggregate statistics',async()=>{
  const f=fixture();await f.run('student_1','apply',forProgram);
  assert.equal((await f.run('teacher_1','stats',forProgram)).active,1);
  const grant=f.db.get(`${prefix}/academy_department_access/${T.accessKey('dept_1','teacher_1')}`);
  grant.active=false;
  await assert.rejects(f.run('teacher_1','stats',forProgram),/department_permission_denied/);
  assert.equal((await f.run('admin_1','stats',forProgram)).active,1);
  grant.active=true;grant.rights=['edit'];
  await assert.rejects(f.run('teacher_1','stats',forProgram),/department_permission_denied/);
});
test('V6.16: invalid registration inputs and unaudited admissions never grant proof',async()=>{
  const f=fixture();await admitFirst(f);seedAcademicEnrollment(f);
  await assert.rejects(f.run('admin_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1',studentUid:'student_1'}),/invalid_revision/);
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'bad/identifier'}),/invalid_identifier/);
  f.app('student_1').status='pending';
  await assert.rejects(f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'}),/program_application_integrity_failed/);
});


test('V6.17: the admitted student sees only their own independently audited cohorts',async()=>{
  const f=fixture();await admitFirst(f);
  seedAcademicEnrollment(f);
  const before=f.db.docs.size;
  assert.deepEqual(await f.run('student_1','registrationCohorts',forProgram),{
    items:[{id:'cohort_1',title:'شعبة تطبيقات',cohortRevision:3,
      provenance:'approved_internal_department_enrollment'}],nextCursor:null});
  assert.equal(f.db.docs.size,before,'discovery must not write documents');
  await assert.rejects(f.run('student_2','registrationCohorts',forProgram),
    /program_admission_required/);
  await assert.rejects(f.run('teacher_1','registrationCohorts',forProgram),
    /permission_denied/);
  await assert.rejects(f.run('student_1','registrationCohorts',
    {...forProgram,studentUid:'student_2'}),/permission_denied/);
  assert.equal((await f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'})).verified,true);
});

test('V6.17: stale or mismatched student membership is not shown; corrupted audit fails closed',async()=>{
  const f=fixture();await admitFirst(f);seedAcademicEnrollment(f);
  const membership=f.db.get(`${prefix}/academy_department_memberships/${D.enrollmentKey('dept_1','cohort_1','student_1')}`);
  membership.active=false;
  assert.deepEqual((await f.run('student_1','registrationCohorts',forProgram)).items,[]);
  membership.active=true;
  f.db.get(`${prefix}/academy_department_records/cohort_1`).current.trackId='other_track';
  assert.deepEqual((await f.run('student_1','registrationCohorts',forProgram)).items,[]);
  f.db.get(`${prefix}/academy_department_records/cohort_1`).current.trackId='track_1';
  f.db.get(`${prefix}/academy_department_records/cohort_1`).current.title='tampered';
  await assert.rejects(f.run('student_1','registrationCohorts',forProgram),
    /course_record_audit_failed/);
});

test('V6.17: admin cohort picker requires verified student, fresh application revision and approve grant',async()=>{
  const f=fixture();await admitFirst(f);seedAcademicEnrollment(f);
  const fields={...forProgram,studentUid:'student_1',expectedRevision:2};
  assert.deepEqual((await f.run('admin_1','registrationCohorts',fields)).items
    .map(item=>item.id),['cohort_1']);
  await assert.rejects(f.run('admin_1','registrationCohorts',forProgram),
    /invalid_revision/);
  await assert.rejects(f.run('admin_1','registrationCohorts',
    {...fields,expectedRevision:1}),/revision_conflict/);
  const grant=f.db.get(`${prefix}/academy_department_access/${T.accessKey('dept_1','admin_1')}`);
  grant.rights=['view'];
  await assert.rejects(f.run('admin_1','registrationCohorts',fields),
    /department_permission_denied/);
  grant.rights=['view','approve'];
  grant.active=false;
  await assert.rejects(f.run('admin_1','registrationCohorts',fields),
    /department_permission_denied/);
});

test('V6.17: cohort picker pages through verified memberships, with no out-of-program results',async()=>{
  const f=fixture();await admitFirst(f);
  // Make 26 independent audited cohort memberships. 25 should appear per page.
  for(let i=0;i<26;i++){
    const id=`cohort_${String(i).padStart(2,'0')}`;
    seedAcademicEnrollment(f,{cohortId:id,enrollmentId:`enroll_${String(i).padStart(2,'0')}`,
      title:`الشعبة ${i+1}`});
  }
  const first=await f.run('student_1','registrationCohorts',forProgram);
  assert.equal(first.items.length,25);
  assert.ok(first.nextCursor);
  const second=await f.run('student_1','registrationCohorts',
    {...forProgram,cursor:first.nextCursor});
  assert.equal(second.items.length,1);
  assert.equal(second.nextCursor,null);
  assert.equal(new Set([...first.items,...second.items].map(row=>row.id)).size,26);
});

test('V6.17: manager operations require an independently active departmental grant',async()=>{
  const f=fixture();await f.run('student_1','apply',forProgram);
  const grant=f.db.get(`${prefix}/academy_department_access/${T.accessKey('dept_1','admin_1')}`);
  grant.active=false;
  for(const [action,fields] of [['stats',{}],['queue',{}],['roster',{}],
    ['admit',{studentUid:'student_1',expectedRevision:1}]]){
    await assert.rejects(f.run('admin_1',action,{...forProgram,...fields}),
      /department_permission_denied/,action);
  }
  grant.active=true;grant.rights=['view'];
  assert.equal((await f.run('admin_1','stats',forProgram)).active,1);
  assert.equal((await f.run('admin_1','roster',forProgram)).items.length,1);
  assert.ok((await f.run('admin_1','queue',forProgram)).policy);
  await assert.rejects(f.run('admin_1','admit',{...forProgram,
    studentUid:'student_1',expectedRevision:1}),/department_permission_denied/);
  assert.equal(f.app('student_1').status,'pending');
  grant.rights=['view','approve'];
  assert.equal((await f.run('admin_1','admit',{...forProgram,
    studentUid:'student_1',expectedRevision:1})).status,'admitted');
});

test('V6.17: validation rejects unrecognized cohort-list arguments and invalid cursors',async()=>{
  const f=fixture();
  await assert.rejects(f.run('student_1','registrationCohorts',
    {...forProgram,cohortId:'cohort_1'}),/invalid_program_request/);
  await assert.rejects(f.run('student_1','registrationCohorts',
    {...forProgram,cursor:'bad/path'}),/invalid_identifier/);
  await assert.rejects(f.run('student_1','registrationCohorts',forProgram),
    /program_admission_required/);
});

// V6.19 catalogue badges are server-derived advisory labels, not authorization.
test('directory state reflects UTC deadline, capacity, and missing configuration',async()=>{
  const f=fixture(1);
  const [open]=(await f.run('student_1','directory')).items;
  assert.equal(open.enrollmentState,'open');
  assert.equal(open.remainingSeats,1);
  await f.run('student_1','apply',forProgram);
  await f.run('admin_1','admit',{...forProgram,studentUid:'student_1',expectedRevision:1});
  const [full]=(await f.run('student_2','directory')).items;
  assert.equal(full.enrollmentState,'waitlist');
  assert.equal(full.remainingSeats,0);
  const [late]=(await f.run('student_2','directory',{},'2026-12-02')).items;
  assert.equal(late.enrollmentState,'closed');
  f.db.put(`${prefix}/academy_catalog/program_1`,{
    ...f.db.get(`${prefix}/academy_catalog/program_1`),seatCapacity:null});
  const [unconfigured]=(await f.run('student_2','directory')).items;
  assert.equal(unconfigured.enrollmentState,'unconfigured');
});
test('directory state does not grant admission or override transaction checks',async()=>{
  const f=fixture(2);
  assert.equal(L.directoryState({seatCapacity:2,startDate:'2026-12-01',
    endDate:'2027-01-31',enrollmentDeadline:'2026-11-30'},
    {admittedCount:0},'2026-11-30'),'open');
  assert.equal(L.directoryState({seatCapacity:2,startDate:'2026-12-01',
    endDate:'2027-01-31',enrollmentDeadline:'2026-11-30'},
    {admittedCount:0},'2026-12-01'),'closed');
  assert.equal(L.directoryState({seatCapacity:2,startDate:'bad',
    endDate:'2027-01-31'},{admittedCount:0},'2026-11-20'),'unavailable');
  const [row]=(await f.run('student_1','directory',{},'2026-12-02')).items;
  assert.equal(row.enrollmentState,'closed');
  await assert.rejects(f.run('student_1','apply',forProgram,'2026-12-02'),
    /program_enrollment_closed/);
});

// V6.21: a student's cohort preference is an auditable request. It cannot
// create membership; a separately reviewed departmental enrollment must do so.
function seedAvailableCohort(f,{cohortId='cohort_1',trackId='track_1',
  capacityStudents=5}={}){
  const approved=(id,type,current)=>({
    schemaVersion:1,institutionId,departmentId:'dept_1',recordId:id,type,
    revision:1,workflowStatus:'approved',current:{...current,active:true}});
  for(const row of [
    approved('term_1','term',{startDate:'2026-09-01',endDate:'2027-02-28'}),
    approved(cohortId,'cohort',{title:'شعبة البرمجة',termId:'term_1',
      specializationId:'spec_1',trackId,capacityStudents}),
  ]){
    f.db.put(`${prefix}/academy_department_records/${row.recordId}`,row);
    f.db.put(`${prefix}/academy_department_audit/${row.recordId}_r1`,{
      institutionId,departmentId:'dept_1',recordId:row.recordId,revision:1,
      digest:D.digestState(row)});
  }
  f.db.put(`${prefix}/academy_department_cohort_counters/${cohortId}`,{
    departmentId:'dept_1',cohortId,activeEnrolled:0});
}
test('V6.21: only admitted student can request an audited matching cohort, without enrollment',async()=>{
  const f=fixture();seedAvailableCohort(f);
  await assert.rejects(f.run('student_1','cohortOptions',forProgram),
    /program_admission_required/);
  await admitFirst(f);
  const options=await f.run('student_1','cohortOptions',forProgram);
  assert.equal(options.items.length,1);
  assert.equal(options.items[0].id,'cohort_1');
  assert.equal(options.items[0].remainingSeats,5);
  const first=await f.run('student_1','cohortRequest',
    {...forProgram,cohortId:'cohort_1'});
  assert.deepEqual(first,{status:'pending',revision:1,unchanged:false});
  assert.equal((await f.run('student_1','cohortMy',forProgram)).request.cohortId,
    'cohort_1');
  assert.equal([...f.db.docs.keys()].some(k=>k.includes('academy_department_memberships/')),
    false);
  assert.deepEqual(await f.run('student_1','cohortRequest',
    {...forProgram,cohortId:'cohort_1'}),{
      status:'pending',revision:1,unchanged:true});
  await assert.rejects(f.run('student_1','cohortRequest',
    {...forProgram,cohortId:'another'}),/cohort_request_already_active/);
});
test('V6.21: manager staging produces audited departmental draft; separate reviewer approves membership',async()=>{
  const f=fixture();seedAvailableCohort(f);await admitFirst(f);
  await f.run('student_1','cohortRequest',{...forProgram,cohortId:'cohort_1'});
  const list=await f.run('admin_1','cohortRequests',forProgram);
  assert.deepEqual(list.items.map(x=>x.studentUid),['student_1']);
  const staged=await f.run('admin_1','cohortStage',
    {...forProgram,studentUid:'student_1',expectedRevision:1});
  assert.equal(staged.status,'staged');
  const draft=f.db.get(`${prefix}/academy_department_records/${staged.recordId}`);
  assert.equal(draft.workflowStatus,'draft');
  assert.equal(draft.pending.payload.cohortId,'cohort_1');
  assert.equal(draft.pending.payload.studentUid,'student_1');
  assert.equal([...f.db.docs.keys()].some(k=>k.includes('academy_department_memberships/')),
    false,'staging alone must not enroll student');
  await assert.rejects(f.run('admin_1','cohortStage',
    {...forProgram,studentUid:'student_1',expectedRevision:1}),
    /revision_conflict/);
  const decide=(uid,action,expectedRevision)=>T.decide({
    db:f.db,auth:auth(uid),input:{institutionId,departmentId:'dept_1',
      recordId:staged.recordId,action,expectedRevision},
    serverTimestamp:()=>'<server-time>',now:()=>new Date().toISOString(),
    verifiedIdentity:identities.student_1});
  await decide('admin_1','submit',1);
  await assert.rejects(decide('admin_1','approve',2),/separation_of_duties/);
  await decide('admin_2','approve',2);
  assert.equal((await f.run('student_1','cohortMy',forProgram))
    .request.departmentStatus,'approved');
  assert.equal((await f.run('student_1','registrationStatus',
    {...forProgram,cohortId:'cohort_1'})).verified,true);
});
test('V6.21: revoked grant, stale admission, tampered cohort or wrong actor blocks staging',async()=>{
  const f=fixture();seedAvailableCohort(f);await admitFirst(f);
  await f.run('student_1','cohortRequest',{...forProgram,cohortId:'cohort_1'});
  await assert.rejects(f.run('teacher_1','cohortRequests',forProgram),/permission_denied/);
  await assert.rejects(f.run('student_1','cohortRequests',forProgram),/permission_denied/);
  const grant=f.db.get(`${prefix}/academy_department_access/${T.accessKey('dept_1','admin_1')}`);
  grant.rights=['view','approve'];
  await assert.rejects(f.run('admin_1','cohortStage',
    {...forProgram,studentUid:'student_1',expectedRevision:1}),
    /department_permission_denied/);
  grant.rights=['view','approve','enroll'];
  f.db.get(`${prefix}/academy_department_records/cohort_1`).current.trackId='wrong';
  await assert.rejects(f.run('admin_1','cohortStage',
    {...forProgram,studentUid:'student_1',expectedRevision:1}),
    /course_cohort_mismatch/);
  f.db.get(`${prefix}/academy_department_records/cohort_1`).current.trackId='track_1';
  await f.run('admin_1','revoke',{...forProgram,studentUid:'student_1',
    expectedRevision:2,reason:'سحب القبول بقرار إداري معتمد'});
  await assert.rejects(f.run('admin_1','cohortStage',
    {...forProgram,studentUid:'student_1',expectedRevision:1}),
    /program_admission_required/);
});
test('V6.21: cancellation, revision guard and audit integrity prevent replay',async()=>{
  const f=fixture();seedAvailableCohort(f);await admitFirst(f);
  await f.run('student_1','cohortRequest',{...forProgram,cohortId:'cohort_1'});
  await assert.rejects(f.run('student_1','cohortCancel',
    {...forProgram,expectedRevision:2}),/revision_conflict/);
  await f.run('student_1','cohortCancel',{...forProgram,expectedRevision:1});
  assert.equal((await f.run('student_1','cohortMy',forProgram)).request.status,'cancelled');
  await assert.rejects(f.run('student_1','cohortRequest',
    {...forProgram,cohortId:'cohort_1'}),/revision_conflict/);
  await f.run('student_1','cohortRequest',
    {...forProgram,cohortId:'cohort_1',expectedRevision:2});
  const row=f.db.get(`${prefix}/academy_program_admissions/program_1/cohort_requests/student_1`);
  row.cohortId='another';
  await assert.rejects(f.run('student_1','cohortMy',forProgram),
    /cohort_request_integrity_failed/);
});
test('V6.21: departmental approval rejects a staged ticket if programme admission is revoked',async()=>{
  const f=fixture();seedAvailableCohort(f);await admitFirst(f);
  await f.run('student_1','cohortRequest',{...forProgram,cohortId:'cohort_1'});
  const staged=await f.run('admin_1','cohortStage',
    {...forProgram,studentUid:'student_1',expectedRevision:1});
  const decide=(uid,action,expectedRevision)=>T.decide({
    db:f.db,auth:auth(uid),input:{institutionId,departmentId:'dept_1',
      recordId:staged.recordId,action,expectedRevision},
    serverTimestamp:()=>'<server-time>',now:()=>new Date().toISOString(),
    verifiedIdentity:identities.student_1});
  await decide('admin_1','submit',1);
  await f.run('admin_1','revoke',{...forProgram,studentUid:'student_1',
    expectedRevision:2,reason:'سحب القبول بعد إحالة الطلب للقسم'});
  await assert.rejects(decide('admin_2','approve',2),/program_admission_required/);
  assert.equal([...f.db.docs.keys()].some(k=>k.includes('academy_department_memberships/')),
    false);
});
test('V6.21: request options exclude unrelated cohorts and fail closed on corrupt audit',async()=>{
  const f=fixture();seedAvailableCohort(f);await admitFirst(f);
  seedAvailableCohort(f,{cohortId:'other_cohort',trackId:'another_track'});
  assert.deepEqual((await f.run('student_1','cohortOptions',forProgram))
    .items.map(x=>x.id),['cohort_1']);
  await assert.rejects(f.run('teacher_1','cohortOptions',forProgram),
    /permission_denied/);
  const audit=f.db.get(`${prefix}/academy_department_audit/cohort_1_r1`);
  audit.digest='corrupted';
  await assert.rejects(f.run('student_1','cohortRequest',
    {...forProgram,cohortId:'cohort_1'}),/course_record_audit_failed/);
});
test('V6.21: decline is audited, requires fresh manager approval, and permits student re-request',async()=>{
  const f=fixture();seedAvailableCohort(f);await admitFirst(f);
  await f.run('student_1','cohortRequest',{...forProgram,cohortId:'cohort_1'});
  await assert.rejects(f.run('admin_1','cohortDecline',{
    ...forProgram,studentUid:'student_1',expectedRevision:1,reason:'bad'}),
    /reason_required/);
  const grant=f.db.get(`${prefix}/academy_department_access/${T.accessKey('dept_1','admin_1')}`);
  grant.rights=['view','enroll'];
  await assert.rejects(f.run('admin_1','cohortDecline',{
    ...forProgram,studentUid:'student_1',expectedRevision:1,
    reason:'الشعبة غير متاحة حاليًا'}),/department_permission_denied/);
  grant.rights=['view','approve','enroll'];
  const denied=await f.run('admin_1','cohortDecline',{
    ...forProgram,studentUid:'student_1',expectedRevision:1,
    reason:'الشعبة غير متاحة حاليًا'});
  assert.deepEqual(denied,{status:'declined',revision:2,unchanged:false});
  const ticket=(await f.run('student_1','cohortMy',forProgram)).request;
  assert.equal(ticket.lastReason,'الشعبة غير متاحة حاليًا');
  await f.run('student_1','cohortRequest',
    {...forProgram,cohortId:'cohort_1',expectedRevision:2});
  assert.equal((await f.run('student_1','cohortMy',forProgram)).request.revision,3);
});

// V6.20: Independent approved weekly schedule with private attendance readback.
const A=require('../functions/academy_attendance_logic.cjs');
const W=require('../functions/academy_program_week.cjs');
function seedWeekRecord(f,id,type,current,revision=2){
  const row={schemaVersion:1,institutionId,departmentId:'dept_1',recordId:id,
    type,revision,workflowStatus:'approved',current:{...current,active:true}};
  f.db.put(`${prefix}/academy_department_records/${id}`,row);
  f.db.put(`${prefix}/academy_department_audit/${id}_r${revision}`,{
    institutionId,departmentId:'dept_1',recordId:id,revision,digest:D.digestState(row)});
  return row;
}
function seedWeek(f){
  seedAcademicEnrollment(f);
  const wd=D.dayOfWeek('2026-11-23');
  seedWeekRecord(f,'staff_1','staff',{title:'معلم البرنامج',userUid:'teacher_1',
    role:'teacher',weeklyCapacityHours:20});
  seedWeekRecord(f,'room_1','resource',{title:'قاعة 1',kind:'classroom',
    capacityStudents:30,units:1,location:'المبنى التعليمي'});
  seedWeekRecord(f,'session_1','session',{title:'أساسيات البرمجة',termId:'term_1',
    cohortId:'cohort_1',trackId:'track_1',staffId:'staff_1',resourceId:'room_1',
    weekday:wd,startMinute:540,endMinute:600});
  return {fromDate:'2026-11-23',programId:'program_1',cohortId:'cohort_1'};
}
function seedAttendance(f,{studentStatus='present',corrupt=false,workflowStatus='approved'}={}){
  const date='2026-11-23',sessionId='session_1';
  const id=A.attendanceId('dept_1',sessionId,date);
  const row={schemaVersion:1,institutionId,departmentId:'dept_1',recordId:id,
    revision:3,sessionId,date,workflowStatus,
    current:{active:true,occurrence:{date,sessionId,cohortId:'cohort_1',
      termId:'term_1',staffId:'staff_1',resourceId:'room_1',
      startMinute:540,endMinute:600},entries:[{studentUid:'student_1',status:studentStatus}]}};
  f.db.put(`${prefix}/academy_department_attendance/${id}`,row);
  f.db.put(`${prefix}/academy_department_attendance_audit/${id}_r3`,{
    institutionId,departmentId:'dept_1',recordId:id,revision:3,
    digest:D.digestState(row)});
  if(corrupt)f.db.get(`${prefix}/academy_department_attendance/${id}`)
    .current.entries[0].status='absent';
  return row;
}
test('V6.20 published directory does not waste pages on drafts',async()=>{
  const f=fixture();
  for(let i=0;i<90;i++)f.db.put(`${prefix}/academy_catalog/draft_${i}`,{
    institutionId,recordId:`draft_${i}`,type:'program',status:'draft'});
  const response=await f.run('student_1','directory');
  assert.deepEqual(response.items.map(x=>x.id),['program_1']);
  assert.equal(response.nextCursor,null);
});
test('V6.20 approved week requires admission and verified cohort; teacher denied',async()=>{
  const f=fixture(),options=seedWeek(f);
  await assert.rejects(f.run('student_1','cohortWeek',options),/program_admission_required/);
  await admitFirst(f);
  const response=await f.run('student_1','cohortWeek',options);
  assert.equal(response.scope,'approved_internal_cohort_timetable_and_own_attendance_only');
  assert.equal(response.readOnly,true);
  assert.equal(response.timeZone,'UTC');
  assert.deepEqual(response.items.map(x=>[x.title,x.date,x.startMinute,x.endMinute,x.attendance.state]),
    [['أساسيات البرمجة','2026-11-23',540,600,'unrecorded']]);
  assert.equal(f.db.docs.has(`${prefix}/academy_department_attendance/`),false);
  await assert.rejects(f.run('teacher_1','cohortWeek',options),/permission_denied/);
  await assert.rejects(f.run('student_2','cohortWeek',options),/program_admission_required/);
  await assert.rejects(f.run('student_1','cohortWeek',{...options,studentUid:'student_2'}),
    /permission_denied/);
});
test('V6.20 attendance exposes only own approved status, even during a draft correction',async()=>{
  const f=fixture();await admitFirst(f);const options=seedWeek(f);
  seedAttendance(f,{workflowStatus:'draft',studentStatus:'late'});
  const response=await f.run('student_1','cohortWeek',options);
  assert.deepEqual(response.items[0].attendance,
    {state:'approved_pending_amendment',studentStatus:'late'});
  assert.ok(!JSON.stringify(response).includes('student_2'));
  assert.ok(!JSON.stringify(response).includes('teacher_1'));
});
test('V6.20 rejects unaudited attendance and audited session tampering',async()=>{
  const f=fixture();await admitFirst(f);const options=seedWeek(f);
  seedAttendance(f,{corrupt:true});
  await assert.rejects(f.run('student_1','cohortWeek',options),
    /attendance_audit_integrity_failed/);
  f.db.get(`${prefix}/academy_department_attendance/${A.attendanceId('dept_1','session_1','2026-11-23')}`)
    .current.entries[0].status='present';
  f.db.get(`${prefix}/academy_department_records/session_1`).current.title='غير معتمد';
  await assert.rejects(f.run('student_1','cohortWeek',options),
    /department_calendar_audit_failed/);
});
test('V6.20 holidays and cancellation remove events; approved reschedule changes day and time',async()=>{
  const f=fixture();await admitFirst(f);const options=seedWeek(f);
  seedWeekRecord(f,'holiday_1','holiday',{title:'يوم إجازة',termId:'term_1',
    date:'2026-11-23',reason:'إجازة معتمدة'});
  assert.equal((await f.run('student_1','cohortWeek',options)).items.length,0);
  f.db.docs.delete(`${prefix}/academy_department_records/holiday_1`);
  seedWeekRecord(f,'exception_1','exception',{sessionId:'session_1',
    date:'2026-11-23',newDate:'2026-11-24',action:'move',reason:'تأجيل الحصة',
    startMinute:600,endMinute:660});
  const entries=(await f.run('student_1','cohortWeek',options)).items;
  assert.equal(entries.length,1);assert.equal(entries[0].date,'2026-11-24');
  assert.equal(entries[0].rescheduled,true);assert.equal(entries[0].startMinute,600);
  const exception=f.db.get(`${prefix}/academy_department_records/exception_1`);
  exception.current={...exception.current,action:'cancel',newDate:null,
    startMinute:null,endMinute:null};
  f.db.get(`${prefix}/academy_department_audit/exception_1_r2`).digest=D.digestState(exception);
  assert.equal((await f.run('student_1','cohortWeek',options)).items.length,0);
});
test('V6.20 administrative weekly access is bound to department grant and revision',async()=>{
  const f=fixture();await admitFirst(f);const options=seedWeek(f);
  const fields={...options,studentUid:'student_1',expectedRevision:2};
  assert.equal((await f.run('admin_1','cohortWeek',fields)).items.length,1);
  await assert.rejects(f.run('admin_1','cohortWeek',
    {...fields,expectedRevision:1}),/revision_conflict/);
  f.db.get(`${prefix}/academy_department_access/${T.accessKey('dept_1','admin_1')}`).active=false;
  await assert.rejects(f.run('admin_1','cohortWeek',fields),/department_permission_denied/);
});
test('V6.20 invalid dates and forged cohort fail safely',async()=>{
  const f=fixture();await admitFirst(f);const options=seedWeek(f);
  for(const date of ['2026-02-30','wrong','9999-12-28'])
    await assert.rejects(f.run('student_1','cohortWeek',
      {...options,fromDate:date}),/invalid_calendar_date|invalid_calendar_range/);
  await assert.rejects(f.run('student_1','cohortWeek',
    {...options,cohortId:'cohort_other'}),/active_course_enrollment_required/);
  f.db.get(`${prefix}/academy_catalog/program_1`).status='draft';
  await assert.rejects(f.run('student_1','cohortWeek',options),/program_not_published/);
});
test('V6.20 standalone attendance helper never returns other students rows',()=>{
  assert.deepEqual(W.attendanceResult(null,{},'student_1'),{state:'unrecorded'});
  const event={date:'2026-11-23',sessionId:'s',cohortId:'c',termId:'t',
    staffId:'p',resourceId:'r',startMinute:600,endMinute:700};
  const row={workflowStatus:'approved',date:event.date,current:{active:true,
    occurrence:event,entries:[{studentUid:'student_2',status:'absent'}]}};
  assert.deepEqual(W.attendanceResult(row,event,'student_1'),
    {state:'not_in_approved_roster'});
});

test('V6.20 avoids leaking schedules tied to retired or unaudited teachers',async()=>{
  const f=fixture();await admitFirst(f);const options=seedWeek(f);
  f.db.get(`${prefix}/academy_department_records/staff_1`).current.active=false;
  await assert.rejects(f.run('student_1','cohortWeek',options),
    /department_calendar_integrity_failed/);
});
