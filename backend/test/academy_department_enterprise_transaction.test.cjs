'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const T=require('../functions/academy_department_enterprise_transaction.cjs');

const inst='school_01',dept='dept_1';
const teacher={uid:'teacher_1',token:{email_verified:true,role:'teacher',institutionId:inst}};
const admin={uid:'admin_1',token:{email_verified:true,role:'admin',institutionId:inst}};
const secondAdmin={uid:'admin_2',token:{email_verified:true,role:'admin',institutionId:inst}};
const user=(uid,role='teacher',institutionId=inst)=>({uid,disabled:false,emailVerified:true,
  customClaims:{institutionId,role}});
const options={serverTimestamp:()=> 'SERVER_TIMESTAMP',now:()=> '2026-11-19T10:00:00Z'};
class Reference {
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(name){return new Collection(this.db,`${this.path}/${name}`);}
  async get(){return this.db.snapshot(this.path);}
}
class Collection {
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Reference(this.db,`${this.path}/${id}`);}
  where(field,op,value){assert.equal(op,'==');return new Query(this.db,this.path,field,value,Infinity);}
}
class Query {
  constructor(db,path,field,value,max){Object.assign(this,{db,path,field,value,max});}
  limit(n){return new Query(this.db,this.path,this.field,this.value,n);}
  async get(){return this.db.query(this);}
}
class FakeDB {
  constructor(){this.rows=new Map();}
  collection(name){return new Collection(this,name);}
  put(path,data){this.rows.set(path,structuredClone(data));}
  snapshot(path){const row=this.rows.get(path);return {exists:row!==undefined,id:path.split('/').at(-1),
    data:()=>structuredClone(row)};}
  query(query){const docs=[...this.rows.entries()].filter(([path,row])=>
    path.startsWith(`${query.path}/`)&&path.slice(query.path.length+1).indexOf('/')===-1&&
    row[query.field]===query.value).slice(0,query.max).map(([path])=>({
      id:path.split('/').at(-1),data:()=>this.snapshot(path).data()}));
    return {docs,size:docs.length};}
  async runTransaction(callback){const writes=[];
    const tx={get:async ref=>ref instanceof Query?this.query(ref):this.snapshot(ref.path),
      set:(ref,data)=>writes.push({path:ref.path,data,create:false}),
      create:(ref,data)=>writes.push({path:ref.path,data,create:true})};
    const result=await callback(tx);
    for(const w of writes)if(w.create&&this.rows.has(w.path))throw new Error('duplicate_document');
    for(const w of writes)this.put(w.path,w.data);
    return result;
  }
}
function setup(){const db=new FakeDB(),root=`institutions/${inst}/academy_catalog`;
  db.put(`${root}/field_1`,{type:'field',recordId:'field_1',institutionId:inst,status:'published'});
  db.put(`${root}/${dept}`,{type:'department',recordId:dept,institutionId:inst,
    parentId:'field_1',status:'published'});
  db.put(`${root}/spec_1`,{type:'discipline',recordId:'spec_1',institutionId:inst,
    parentId:'field_1',departmentId:dept,status:'published'});
  return db;
}
async function grant(db,who,rights,expectedRevision=0){return T.grant({db,auth:admin,
  input:{institutionId:inst,departmentId:dept,userUid:who.uid,rights,active:true,expectedRevision},
  target:user(who.uid,who.token.role),...options});}
async function reviewGrant(db,who,revision,action='approve',reviewer=secondAdmin){
  return T.grantDecision({db,auth:reviewer,input:{institutionId:inst,
    departmentId:dept,userUid:who.uid,action,expectedRevision:revision},
    target:user(who.uid,who.token.role),...options});
}
async function start(db){
  const teacherProposal=await grant(db,teacher,['view','edit','schedule','enroll']);
  await reviewGrant(db,teacher,teacherProposal.revision);
  const adminProposal=await grant(db,admin,['view','approve']);
  await reviewGrant(db,admin,adminProposal.revision);
}
function input(recordId,type,payload,expectedRevision=0,mode='upsert'){
  return {institutionId:inst,departmentId:dept,recordId,type,payload,mode,expectedRevision,
    ...(mode==='retire'?{reason:'إلغاء بعد نقل الاعتماد والسجلات التابعة'}:{})};
}
async function save(db,form,identity){return T.save({db,auth:teacher,input:form,
  verifiedIdentity:identity,...options});}
async function decision(db,who,recordId,action,expectedRevision,identity){return T.decide({
  db,auth:who,input:{institutionId:inst,departmentId:dept,recordId,action,expectedRevision},
  verifiedIdentity:identity,...options});}
async function approve(db,recordId,type,payload,identity){
  const saved=await save(db,input(recordId,type,payload),identity);
  const submitted=await decision(db,teacher,recordId,'submit',saved.revision);
  return decision(db,admin,recordId,'approve',submitted.revision,identity);
}
const term={title:'الفصل الأول',startDate:'2026-09-01',endDate:'2026-12-31',timeZone:'Asia/Aden'};
const cohort={title:'الشعبة ألف',termId:'term_1',specializationId:'spec_1',capacityStudents:2};
const staff={title:'المعلم',userUid:'teacher_2',role:'teacher',weeklyCapacityHours:10};
const room={title:'المعمل الرئيسي',kind:'lab',capacityStudents:2,units:1,location:'المبنى أ'};
const enrollment=(studentUid)=>({studentUid,cohortId:'cohort_1',enrolledOn:'2026-09-02',
  sourceReference:`admission-2026-${studentUid}`});
const session={title:'درس أساسيات',termId:'term_1',cohortId:'cohort_1',staffId:'staff_1',
  resourceId:'room_1',weekday:2,startMinute:540,endMinute:600};
async function seedTeaching(db){
  await approve(db,'term_1','term',term);
  await approve(db,'cohort_1','cohort',cohort);
  await approve(db,'staff_1','staff',staff,user('teacher_2'));
  await approve(db,'room_1','resource',room);
  await approve(db,'enroll_1','enrollment',enrollment('student_1'),user('student_1','student'));
}
test('admin grants per-department rights with revision control and append-only audits',async()=>{
  const db=setup();await start(db);
  const p=T.paths(db,inst,dept);
  const acl=db.snapshot(p.access.doc(T.accessKey(dept,teacher.uid)).path).data();
  assert.deepEqual(acl.rights,['edit','enroll','schedule','view']);
  assert.equal(db.rows.size,9); // 3 catalog + 2 grants + 4 immutable grant decision events.
  await assert.rejects(()=>grant(db,teacher,['view','edit'],0),/revision_conflict/);
  await assert.rejects(()=>grant(db,teacher,['view','approve'],2),/invalid_department_grant/);
  const removed=await grant(db,teacher,['view'],2);
  assert.equal(removed.revision,3);
  assert.deepEqual(db.snapshot(p.access.doc(T.accessKey(dept,teacher.uid)).path).data().rights,
    ['edit','enroll','schedule','view']); // Requested rights not yet in force.
  await assert.rejects(()=>reviewGrant(db,teacher,3,'approve',admin),/separation_of_duties/);
  await reviewGrant(db,teacher,3);
  await assert.rejects(()=>save(db,input('term_1','term',term)),/department_permission_denied/);
});
test('sensitive ACL grants are ineffective until a different institutional admin approves',async()=>{
  const db=setup();
  const proposal=await grant(db,teacher,['view','schedule']);
  assert.equal(proposal.status,'submitted');
  await assert.rejects(()=>save(db,input('term_1','term',term)),
    /department_permission_denied/);
  await assert.rejects(()=>grant(db,teacher,['view','edit'],1),/grant_under_review/);
  const result=await reviewGrant(db,teacher,proposal.revision,'reject');
  assert.equal(result.status,'rejected');
  await assert.rejects(()=>save(db,input('term_1','term',term)),
    /department_permission_denied/);
  const proposal2=await grant(db,teacher,['view','schedule'],2);
  const approval=await reviewGrant(db,teacher,proposal2.revision);
  assert.equal(approval.status,'approved');
  assert.equal((await save(db,input('term_1','term',term))).revision,1);
});
test('institution-approved terms, staff, cohorts, enrollments and room-safe schedules',async()=>{
  const db=setup();await start(db);await seedTeaching(db);
  await approve(db,'enroll_2','enrollment',enrollment('student_2'),user('student_2','student'));
  const count=T.paths(db,inst,dept).counters.doc('cohort_1');
  assert.equal(db.snapshot(count.path).data().activeEnrolled,2);
  const before=db.rows.size;
  await assert.rejects(()=>approve(db,'enroll_3','enrollment',enrollment('student_3'),
    user('student_3','student')),/cohort_capacity_exceeded/);
  assert.equal(db.snapshot(count.path).data().activeEnrolled,2);
  assert.equal(db.rows.size,before+3); // failed approval keeps draft + submit audits only.
  const done=await approve(db,'session_1','session',session);
  assert.equal(done.status,'approved');
  await assert.rejects(()=>approve(db,'session_2','session',{...session,title:'تعارض',
    startMinute:560,endMinute:620}),/schedule_conflict/);
  const row=db.snapshot(T.paths(db,inst,dept,'session_1').record.path).data();
  assert.equal(row.current.resourceId,'room_1');
  assert.equal(row.current.approvedBy,admin.uid);
});
test('student identity, uniqueness, correction and retirement all respect capacity',async()=>{
  const db=setup();await start(db);await seedTeaching(db);
  await assert.rejects(()=>approve(db,'enroll_invalid','enrollment',enrollment('student_2'),
    user('student_2','student','school_02')),/unverified_department_identity/);
  await assert.rejects(()=>approve(db,'enroll_dup','enrollment',enrollment('student_1'),
    user('student_1','student')),/duplicate_active_enrollment/);
  const p=T.paths(db,inst,dept,'enroll_1');
  const initial=db.snapshot(p.record.path).data();
  const correction=await save(db,input('enroll_1','enrollment',
    {...enrollment('student_1'),sourceReference:'admission-2026-correction'},initial.revision),
  user('student_1','student'));
  const submitted=await decision(db,teacher,'enroll_1','submit',correction.revision);
  await decision(db,admin,'enroll_1','approve',submitted.revision,user('student_1','student'));
  assert.equal(db.snapshot(T.paths(db,inst,dept).counters.doc('cohort_1').path)
    .data().activeEnrolled,1);
  const latest=db.snapshot(p.record.path).data();
  const retirement=await save(db,input('enroll_1','enrollment',null,latest.revision,'retire'));
  const retiredSubmitted=await decision(db,teacher,'enroll_1','submit',retirement.revision);
  await decision(db,admin,'enroll_1','approve',retiredSubmitted.revision);
  assert.equal(db.snapshot(T.paths(db,inst,dept).counters.doc('cohort_1').path)
    .data().activeEnrolled,0);
  await approve(db,'enroll_replacement','enrollment',enrollment('student_1'),user('student_1','student'));
});
test('holidays and rescheduling validate term boundaries and dependent record retirement',async()=>{
  const db=setup();await start(db);await seedTeaching(db);
  await approve(db,'session_1','session',session);
  await approve(db,'holiday_1','holiday',{title:'إجازة',termId:'term_1',
    date:'2026-11-24',reason:'عطلة رسمية'});
  await assert.rejects(()=>approve(db,'bad_exception','exception',{sessionId:'session_1',
    date:'2026-11-24',action:'move',reason:'إعادة الجدولة داخل عطلة معتمدة',
    startMinute:600,endMinute:660}),/holiday_move_forbidden/);
  await approve(db,'exception_1','exception',{sessionId:'session_1',date:'2026-11-17',
    newDate:'2026-11-18',action:'move',reason:'تعويض الفترة بسبب ظرف طارئ',
    startMinute:660,endMinute:720});
  await assert.rejects(()=>approve(db,'holiday_bad','holiday',{title:'عطلة متأخرة',
    termId:'term_1',date:'2026-11-18',reason:'عطلة بعد نقل الحصة'}),
  /holiday_collides_reschedule/);
  const p=T.paths(db,inst,dept,'term_1'),before=db.snapshot(p.record.path).data();
  const retired=await save(db,input('term_1','term',null,before.revision,'retire'));
  const submitted=await decision(db,teacher,'term_1','submit',retired.revision);
  await assert.rejects(()=>decision(db,admin,'term_1','approve',submitted.revision),
    /active_operational_dependents/);
  assert.equal(db.snapshot(p.record.path).data().workflowStatus,'submitted');
});
test('cross-institution, missing department, role spoofing and self-approval are blocked',async()=>{
  const db=setup();await start(db);
  await assert.rejects(()=>save(db,{...input('term_1','term',term),departmentId:'dept_2'}),
    /department_not_published/);
  await assert.rejects(()=>T.save({db,auth:{...teacher,token:{...teacher.token,institutionId:'school_02'}},
    input:input('term_1','term',term),...options}),/permission_denied/);
  const saved=await save(db,input('term_1','term',term));
  await decision(db,teacher,'term_1','submit',saved.revision);
  await assert.rejects(()=>decision(db,{...admin,uid:'teacher_1'},'term_1','approve',2),
    /department_permission_denied|separation_of_duties/);
  assert.equal(db.snapshot(T.paths(db,inst,dept,'term_1').record.path).data().current,null);
});
test('live staff, room and semester corrections cannot invalidate already-approved classes',async()=>{
  const db=setup();await start(db);await seedTeaching(db);
  await approve(db,'session_1','session',session);
  const p=T.paths(db,inst,dept);
  const update=async (recordId,type,payload,identity)=>{
    const prior=db.snapshot(p.records.doc(recordId).path).data();
    const saved=await save(db,input(recordId,type,payload,prior.revision),identity);
    const submitted=await decision(db,teacher,recordId,'submit',saved.revision);
    return decision(db,admin,recordId,'approve',submitted.revision,identity);
  };
  await assert.rejects(()=>update('term_1','term',{...term,startDate:'2026-10-01'}),
    /term_has_active_cohorts/);
  await assert.rejects(()=>update('staff_1','staff',{...staff,weeklyCapacityHours:0},
    user('teacher_2')),/staff_has_active_sessions/);
  await assert.rejects(()=>update('room_1','resource',{...room,capacityStudents:0}),
    /resource_capacity_below_enrollment/);
  await assert.rejects(()=>update('cohort_1','cohort',{...cohort,termId:'term_2'}),
    /missing_approved_term/);
  assert.equal(db.snapshot(p.records.doc('room_1').path).data().current.capacityStudents,2);
});
test('multi-editor dry-run and committed draft batch remain atomic, audited and unapproved',async()=>{
  const db=setup();await start(db);
  const item=(id,type,payload)=>({recordId:id,type,payload,mode:'upsert',expectedRevision:0});
  const items=[item('term_batch','term',term),item('staff_batch','staff',staff),
    item('resource_batch','resource',room)];
  const before=db.rows.size;
  const base={institutionId:inst,departmentId:dept,items,preview:true};
  const identities={teacher_2:user('teacher_2')};
  const preview=await T.batchSave({db,auth:teacher,input:base,identities,
    batchId:'batch_one',...options});
  assert.equal(preview.items.length,3);
  assert.equal(db.rows.size,before);
  const saved=await T.batchSave({db,auth:teacher,input:{...base,preview:false},
    identities,batchId:'batch_two',...options});
  assert.equal(saved.approvalRequired,true);
  assert.equal(db.rows.size,before+6);
  const p=T.paths(db,inst,dept);
  for(const item of items){
    const row=db.snapshot(p.records.doc(item.recordId).path).data();
    assert.equal(row.workflowStatus,'draft');assert.equal(row.current,null);
    assert.equal(db.snapshot(p.audit.doc(`${item.recordId}_r1`).path).data().batchId,'batch_two');
  }
  await assert.rejects(()=>T.batchSave({db,auth:teacher,input:{...base,preview:false},
    identities,batchId:'batch_conflict',...options}),/revision_conflict/);
  assert.equal(db.rows.size,before+6);
});
test('batch rejects duplicates, unverified identities and any invalid item without partial writes',async()=>{
  const db=setup();await start(db);
  const item=(id,type,payload)=>({recordId:id,type,payload,mode:'upsert',expectedRevision:0});
  const base={institutionId:inst,departmentId:dept,preview:false};
  const extras={db,auth:teacher,batchId:'batch_guard',...options};
  const originalSize=db.rows.size;
  await assert.rejects(()=>T.batchSave({...extras,input:{...base,
    items:[item('dup_1','term',term),item('dup_1','term',term)]}}),
  /duplicate_batch_record/);
  await assert.rejects(()=>T.batchSave({...extras,input:{...base,
    items:[item('good_1','term',term),item('bad_1','resource',{...room,units:-10})]}}),
  /invalid_operational_payload/);
  await assert.rejects(()=>T.batchSave({...extras,input:{...base,
    items:[item('good_1','term',term),item('staff_1','staff',staff)]}}),
  /unverified_department_identity/);
  assert.equal(db.rows.size,originalSize);
});
test('academic track is pinned to a published specialization, and cannot change with students',async()=>{
  const db=setup();await start(db);
  const root=`institutions/${inst}/academy_catalog`;
  db.put(`${root}/track_1`,{recordId:'track_1',institutionId:inst,
    type:'track',parentId:'spec_1',status:'published'});
  db.put(`${root}/track_2`,{recordId:'track_2',institutionId:inst,
    type:'track',parentId:'spec_1',status:'published'});
  await approve(db,'term_1','term',term);
  await approve(db,'cohort_1','cohort',{...cohort,trackId:'track_1'});
  await approve(db,'staff_1','staff',staff,user('teacher_2'));
  await approve(db,'room_1','resource',room);
  await approve(db,'enroll_1','enrollment',enrollment('student_1'),user('student_1','student'));
  await assert.rejects(()=>approve(db,'bad_session','session',{...session,trackId:'track_2'}),
    /session_track_mismatch/);
  await approve(db,'session_1','session',{...session,trackId:'track_1'});
  const p=T.paths(db,inst,dept);
  const old=db.snapshot(p.records.doc('cohort_1').path).data();
  const draft=await save(db,input('cohort_1','cohort',
    {...cohort,trackId:'track_2'},old.revision));
  await decision(db,teacher,'cohort_1','submit',draft.revision);
  await assert.rejects(()=>decision(db,admin,'cohort_1','approve',draft.revision+1),
    /cohort_track_has_active_dependents/);
});
test('department plan and quality review bind to approved cohort, term and owner',async()=>{
  const db=setup();await start(db);await seedTeaching(db);
  const plan={title:'خطة تدريس الشعبة',termId:'term_1',cohortId:'cohort_1',
    startDate:'2026-09-01',endDate:'2026-12-30',plannedHours:120,
    budgetAmount:15000,currency:'YER',deliverables:'تطوير جودة التعلم',
    ownerStaffId:'staff_1',progress:'planned'};
  await approve(db,'plan_1','plan',plan);
  await approve(db,'review_1','review',{title:'متابعة الخطة',planId:'plan_1',
    reviewedOn:'2026-11-20',dueDate:'2026-11-30',score:80,finding:'تحسين متابعة الطلاب',
    correctiveAction:'توثيق المهام',ownerStaffId:'staff_1',progress:'open'});
  const p=T.paths(db,inst,dept);
  const old=db.snapshot(p.records.doc('plan_1').path).data();
  const saved=await save(db,input('plan_1','plan',null,old.revision,'retire'));
  await decision(db,teacher,'plan_1','submit',saved.revision);
  await assert.rejects(()=>decision(db,admin,'plan_1','approve',saved.revision+1),
    /active_operational_dependents/);
  await approve(db,'term_2','term',{...term,startDate:'2026-09-01'});
  await assert.rejects(()=>approve(db,'plan_bad','plan',{...plan,termId:'term_2'}),
    /plan_cohort_term_mismatch/);
});
test('a forged prior approved record cannot be edited by single or bulk drafting',async()=>{
  const db=setup();await start(db);
  await approve(db,'term_1','term',term);
  const p=T.paths(db,inst,dept,'term_1');
  const row=db.snapshot(p.record.path).data();
  db.put(p.record.path,{...row,current:{...row.current,title:'مزور'}});
  await assert.rejects(()=>save(db,input('term_1','term',term,row.revision)),
    /department_audit_integrity_failed/);
  await assert.rejects(()=>T.batchSave({db,auth:teacher,input:{institutionId:inst,
    departmentId:dept,preview:true,items:[{recordId:'term_1',type:'term',
      payload:term,mode:'upsert',expectedRevision:row.revision}]},
    batchId:'batch_integrity',...options}),/department_audit_integrity_failed/);
});
