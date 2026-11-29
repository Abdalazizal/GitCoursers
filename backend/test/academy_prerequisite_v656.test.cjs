'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createHash}=require('node:crypto');
const Receipt=require('../functions/academy_prerequisite_receipt.cjs');
const XLSX=require('../functions/academy_prerequisite_xlsx_import.cjs');
const {zip}=require('../functions/academy_timetable_xlsx.cjs');
const Recognition=require('../functions/academy_prerequisite_recognitions.cjs');
const Epoch=require('../functions/academy_prerequisite_evidence_epoch.cjs');
const Graph=require('../functions/academy_prerequisite_graph_layout.cjs');
const Unlock=require('../functions/academy_prerequisite_unlock_notifications.cjs');
const Access=require('../functions/academy_prerequisite_access.cjs');
const Course=require('../functions/academy_course_progress_transaction.cjs');
const Cohort=require('../functions/academy_competency_cohort_transaction.cjs');
const Proof=require('../functions/academy_lesson_completion_transaction.cjs');
const T=require('../functions/academy_training_assignments_transaction.cjs');
const Logic=require('../functions/academy_prerequisite_logic.cjs');
const Scan=require('../functions/academy_prerequisite_cohort_logic.cjs');

const inst='school_1',course='course_1',cohort='cohort_1',student='student_1';
const admin1={uid:'admin_1',token:{role:'admin',institutionId:inst,email_verified:true}};
const admin2={uid:'admin_2',token:{role:'admin',institutionId:inst,email_verified:true}};
const learner={uid:student,token:{role:'student',institutionId:inst,email_verified:true}};
const now=()=>new Date('2026-11-22T18:00:00.000Z'),timestamp=()=>1111;
const anc={course:{recordId:course,revision:1,status:'published',outline:[]},
  department:{recordId:'dep_1'},program:{recordId:'prog_1'},track:{recordId:'track_1'}};
Course.courseAncestry=async()=>anc;
Cohort.permission=async(_tx,_root,_anc,auth)=>{
  if(!['admin','teacher'].includes(auth.token.role))throw Error('permission_denied');
};
Proof.employeeProof=async()=>({enrollmentRecordId:'enrollment_1'});
T.learner=async()=>({proof:{enrollmentRecordId:'enrollment_1'}});

class Doc{
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(name){return new Col(this.db,this.path+'/'+name);}
  get parent(){return new Col(this.db,this.path.split('/').slice(0,-1).join('/'));}
}
class Col{
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  doc(id){return new Doc(this.db,this.path+'/'+id);}
  get parent(){return new Doc(this.db,this.path.split('/').slice(0,-1).join('/'));}
}
class DB{
  constructor(){this.docs=new Map();}
  collection(name){return new Col(this,name);}
  get(path){return this.docs.get(path);}
  set(path,val){this.docs.set(path,structuredClone(val));}
  snap(ref){return {id:ref.id,ref,exists:this.docs.has(ref.path),
    data:()=>structuredClone(this.docs.get(ref.path))};}
  async runTransaction(fn){let reads=true;const writes=[];
    const tx={get:async ref=>{if(!reads)throw Error('read_after_write');return this.snap(ref);},
      set:(ref,val)=>{reads=false;writes.push(['set',ref,val]);},
      create:(ref,val)=>{reads=false;writes.push(['create',ref,val]);}};
    const result=await fn(tx);
    for(const [mode,ref] of writes)if(mode==='create'&&this.docs.has(ref.path))throw Error('already_exists');
    for(const [,ref,val] of writes)this.set(ref.path,val);
    return result;
  }
}
const args=(db,auth,action,extra={})=>({db,input:{action,institutionId:inst,
  courseId:course,cohortId:cohort,studentUid:student,credentialType:'certificate',
  credentialId:'credential_1',...extra},auth,now,serverTimestamp:timestamp});

// Pure format + strict boundary validation.
test('V6.56 XLSX policy import template is readable and normalized',()=>{
  const bytes=XLSX.template(),rows=XLSX.parse(bytes);
  assert.equal(rows.length,1);assert.equal(rows[0].profile.targetId,'lesson_advanced');
  assert.equal(rows[0].profile.conditions[0].id,'lesson_basic');
  assert.equal(rows[0].profile.requiredCount,1);
});
test('V6.56 XLSX import refuses malformed, truncated, or oversized packages',()=>{
  assert.throws(()=>XLSX.unzip(Buffer.alloc(0)),/size_rejected/);
  const good=XLSX.template();
  assert.throws(()=>XLSX.parse(Buffer.concat([good,Buffer.alloc(92000)])),/size_rejected/);
  assert.throws(()=>XLSX.parse(good.subarray(0,good.length-55)),/zip_invalid|size_rejected/);
});
test('V6.56 XLSX imports reject formulas even when valid ZIP CRC',()=>{
  const good=XLSX.template(),files=XLSX.unzip(good);
  const content=files.get('xl/worksheets/sheet1.xml');
  files.set('xl/worksheets/sheet1.xml',content.replace('<sheetData>','<sheetData><f>1+1</f>'));
  const evil=zip([...files]);
  assert.throws(()=>XLSX.parse(evil),/unsafe_xml/);
});
test('V6.56 XLSX imports reject Excel macros and external links',()=>{
  const files=XLSX.unzip(XLSX.template());
  files.set('xl/vbaProject.bin','danger');
  assert.throws(()=>XLSX.unzip(zip([...files])),/zip_unsafe/);
  files.delete('xl/vbaProject.bin');files.set('xl/externalLinks/externalLink1.xml','<xml/>');
  assert.throws(()=>XLSX.unzip(zip([...files])),/zip_unsafe/);
});
test('V6.56 XLSX imports reject missing condition and non-numeric grade',()=>{
  const files=XLSX.unzip(XLSX.template());
  files.set('xl/worksheets/sheet2.xml',files.get('xl/worksheets/sheet2.xml')
    .replace(/<row r="2">[\s\S]*?<\/row>/,''));
  assert.throws(()=>XLSX.parse(zip([...files])),/batch_limit|missing_conditions/);
});
test('V6.56 XLSX rejects tampered CRC before interpreting workbook',()=>{
  const damaged=Buffer.from(XLSX.template());
  const end=damaged.lastIndexOf(Buffer.from([0x50,0x4b,0x05,0x06]));
  const central=damaged.readUInt32LE(end+16);
  damaged[central+16]^=0xff;
  assert.throws(()=>XLSX.unzip(damaged),/checksum_invalid|zip_invalid/);
});
test('V6.56 credential types have strict mastery threshold and explicit scope',()=>{
  assert.ok(Logic.TYPES.has('certificate'));
  assert.ok(Logic.TYPES.has('equivalency'));
  assert.throws(()=>Logic.profile({title:'شهادة',targetType:'lesson',targetId:'lesson_2',
    strategy:'all',effect:'block',conditions:[{type:'certificate',id:'cert_1',minScore:75}]}),/invalid_prerequisite_score/);
});
test('V6.56 recognition identities partition tenant, student, and cohort',()=>{
  const v=Recognition.key(inst,course,cohort,student,'certificate','cred_1');
  assert.notEqual(v,Recognition.key(inst,course,cohort,'student_2','certificate','cred_1'));
  assert.notEqual(v,Recognition.key(inst,course,'cohort_2',student,'certificate','cred_1'));
  assert.notEqual(v,Recognition.key(inst,course,cohort,student,'equivalency','cred_1'));
});
test('V6.56 credential recognition requires independent approval and revocation invalidates proof',async()=>{
  const db=new DB(),sha=createHash('sha256').update('proof').digest('hex');
  const input={expectedRevision:0,issuer:'Approved school',reference:'record-2017-001',
    evidenceSha256:sha,expiresOn:''};
  const requested=await Recognition.run(args(db,admin1,'recognitionRequest',input));
  assert.equal(requested.item.status,'submitted');
  await assert.rejects(Recognition.run(args(db,admin1,'recognitionReview',{
    expectedRevision:1,decision:'approve',reason:'Approved by reviewer'})),/separation_of_duties/);
  const approved=await Recognition.run(args(db,admin2,'recognitionReview',{
    expectedRevision:1,decision:'approve',reason:'Independently examined evidence'}));
  assert.equal(approved.item.status,'approved');
  const root=db.collection('institutions').doc(inst);
  assert.equal(await db.runTransaction(tx=>Recognition.isRecognized(tx,root,course,
    cohort,student,'certificate','credential_1',now())),true);
  assert.equal((await Recognition.run(args(db,learner,'recognitionStatus'))).item.status,'approved');
  await assert.rejects(Recognition.run(args(db,admin1,'recognitionRevoke',{
    expectedRevision:2,reason:'Review found a problem'})),/revoke_not_allowed/);
  const revoked=await Recognition.run(args(db,admin2,'recognitionRevoke',{
    expectedRevision:2,reason:'Credential evidence no longer valid'}));
  assert.equal(revoked.item.status,'revoked');
  assert.equal(await db.runTransaction(tx=>Recognition.isRecognized(tx,root,course,
    cohort,student,'certificate','credential_1',now())),false);
  assert.equal(await db.runTransaction(tx=>Epoch.one(tx,root,cohort)),3);
});
test('V6.56 audited credential recognition rejects unauthorized evidence rewriting',async()=>{
  const db=new DB(),sha='a'.repeat(64);
  await Recognition.run(args(db,admin1,'recognitionRequest',{expectedRevision:0,
    issuer:'Verified issuer',reference:'credential-paper-109',evidenceSha256:sha,expiresOn:''}));
  const key=Recognition.key(inst,course,cohort,student,'certificate','credential_1');
  const path=`institutions/${inst}/academy_prerequisite_recognitions/${key}`;
  db.set(path,{...db.get(path),issuer:'Attacker'});
  await assert.rejects(Recognition.run(args(db,admin1,'recognitionStatus')),/audit_failed/);
});
test('V6.56 epoch receipts stable across reordered Firestore keys and catch alterations',async()=>{
  const db=new DB(),root=db.collection('institutions').doc(inst);
  await db.runTransaction(tx=>Epoch.bump(tx,root,cohort,timestamp));
  const id=Epoch.suffix(cohort),path=`institutions/${inst}/academy_prerequisite_evidence_epochs/${id}`,
    row=db.get(path);
  db.set(path,Object.fromEntries(Object.entries(row).reverse()));
  assert.equal(await db.runTransaction(tx=>Epoch.one(tx,root,cohort)),1);
  db.set(path,{...row,revision:19});
  await assert.rejects(db.runTransaction(tx=>Epoch.one(tx,root,cohort)),/audit_failed/);
});
test('V6.56 evidence epoch changes invalidate completed cohort scans immediately',()=>{
  const policy={revision:2},at=now().getTime(),pDigest='b'.repeat(64);
  const guards={courseRevision:1,prerequisiteGlobalEpoch:2,prerequisiteCohortEpoch:5};
  const scan={expiresAt:at+100000,policyRevision:2,policyDigest:pDigest,...guards};
  assert.equal(Scan.matches(scan,guards,policy,pDigest,at),true);
  const complete=Object.fromEntries(Scan.GUARDS.map(k=>[k,guards[k]??1]));
  Object.assign(scan,complete);
  assert.equal(Scan.matches(scan,complete,policy,pDigest,at),true);
  assert.equal(Scan.matches(scan,{...complete,prerequisiteCohortEpoch:6},policy,pDigest,at),false);
  assert.equal(Scan.matches(scan,{...complete,prerequisiteGlobalEpoch:3},policy,pDigest,at),false);
});
test('V6.56 visual graph coordinates reject invalid nodes and preserve data shape',()=>{
  assert.deepEqual(Graph.normalize({'lesson:one':{x:12,y:34}}),{'lesson:one':{x:12,y:34}});
  assert.throws(()=>Graph.normalize({'lesson:one':{x:-1,y:10}}),/layout_position/);
  assert.throws(()=>Graph.normalize({'certificate:cert_1':{x:0,y:0}}),/layout_node/);
  assert.throws(()=>Graph.normalize({'lesson:one':{x:0,y:3,grade:100}}),/layout_position/);
});
test('V6.56 visual layout saved with revision and audited, no grade writes',async()=>{
  const db=new DB();const saved=await Graph.run({db,
    input:{institutionId:inst,courseId:course,action:'graphLayoutSave',
      expectedRevision:0,points:{'lesson:lesson_1':{x:30,y:50}}},
    auth:admin1,serverTimestamp:timestamp});
  assert.equal(saved.revision,1);
  const loaded=await Graph.run({db,input:{institutionId:inst,courseId:course,
    action:'graphLayoutGet'},auth:admin1});
  assert.deepEqual(loaded.points,saved.points);
  assert.equal(loaded.noAccessChanges,true);
  assert.equal(db.docs.size,2);
  await assert.rejects(Graph.run({db,input:{institutionId:inst,courseId:course,
    action:'graphLayoutSave',expectedRevision:0,points:{}},auth:admin1}),/revision_conflict/);
});
test('V6.56 opt-in unlock subscription delivers only after trusted eligibility',async()=>{
  const db=new DB(),pol={policyId:'pr_'+'a'.repeat(22),revision:2,effect:'block'};
  let eligible=false;
  Access.activePolicy=async()=>pol;
  Access.evaluateTarget=async()=>({allowed:eligible,reason:eligible?'requirements_met':'prerequisites_missing'});
  const input={institutionId:inst,courseId:course,cohortId:cohort,targetType:'lesson',
    targetId:'lesson_1'};
  const subscribed=await Unlock.run({db,input:{...input,action:'unlockSubscribe',
    expectedRevision:0},auth:learner,now,serverTimestamp:timestamp});
  assert.equal(subscribed.status,'armed');
  const id=Unlock.id(inst,course,cohort,student,'lesson','lesson_1');
  const ref=db.collection('institutions').doc(inst)
    .collection('academy_prerequisite_unlock_subscriptions').doc(id);
  const user={uid:student,disabled:false,emailVerified:true,
    customClaims:{role:'student',institutionId:inst}};
  const before=await Unlock.processOne({db,ref,user,now,serverTimestamp:timestamp});
  assert.equal(before,'armed');
  eligible=true;
  const later=()=>new Date(now().getTime()+Unlock.PERIOD+1);
  const delivered=await Unlock.processOne({db,ref,user,now:later,serverTimestamp:timestamp});
  assert.equal(delivered,'delivered');
  assert.equal(db.get(ref.path).status,'delivered');
  assert.equal([...db.docs.keys()].filter(p=>p.includes('/academy_learning_notifications/')).length,1);
  assert.equal(await Unlock.processOne({db,ref,user,now:later,serverTimestamp:timestamp}),'skipped');
});
test('V6.56 unlock subscription is cancelled if student loses verified identity',async()=>{
  const db=new DB(),input={institutionId:inst,courseId:course,cohortId:cohort,
    targetType:'lesson',targetId:'lesson_1'};
  Access.activePolicy=async()=>({policyId:'pr_'+'a'.repeat(22),revision:2,effect:'block'});
  Access.evaluateTarget=async()=>({allowed:false,reason:'prerequisites_missing'});
  await Unlock.run({db,input:{...input,action:'unlockSubscribe',expectedRevision:0},
    auth:learner,now,serverTimestamp:timestamp});
  const id=Unlock.id(inst,course,cohort,student,'lesson','lesson_1');
  const ref=db.collection('institutions').doc(inst)
    .collection('academy_prerequisite_unlock_subscriptions').doc(id);
  assert.equal(await Unlock.processOne({db,ref,
    user:{uid:student,disabled:true},now,serverTimestamp:timestamp}),'cancelled');
  assert.equal([...db.docs.keys()].filter(p=>p.includes('/academy_learning_notifications/')).length,0);
});
test('V6.56 prior-course link respects independently approved large-course batch epochs',async()=>{
  const db=new DB(),prior='prior_course',H=require('../functions/academy_lesson_completion_logic.cjs'),
    B=require('../functions/academy_completion_batch_logic.cjs'),
    L=require('../functions/academy_training_assignments_logic.cjs');
  Course.courseAncestry=async(_tx,_root,_inst,id)=>({...anc,course:{...anc.course,recordId:id}});
  const id=H.entryId('course',prior,null,cohort,'enrollment_1',student);
  const row={recordId:id,kind:'course',institutionId:inst,courseId:prior,
    studentUid:student,cohortId:cohort,enrollmentRecordId:'enrollment_1',
    courseRevision:1,lessonCount:150,lessonSetDigest:'a'.repeat(64),
    status:'approved',revision:1,batchVersion:1,catalogEpoch:0,studentEpoch:0};
  db.set(`institutions/${inst}/academy_course_completions/${id}`,row);
  db.set(`institutions/${inst}/academy_course_completion_audit/${id}_r1`,
    {recordId:id,revision:1,digest:L.digest(row)});
  const root=db.collection('institutions').doc(inst);
  const fact={type:'course',id:prior,minScore:100};
  const run=()=>db.runTransaction(tx=>Access.sourcePassed(tx,root,
    anc.course,fact,student,cohort,{enrollmentRecordId:'enrollment_1'}));
  assert.equal(await run(),true);
  const epochPath=`institutions/${inst}/academy_completion_student_epochs/${id}`;
  db.set(epochPath,{schemaVersion:1,institutionId:inst,courseId:prior,
    recordId:id,revision:1});
  assert.equal(await run(),false);
  assert.equal(await db.runTransaction(tx=>B.getEpoch(tx,root,prior,id)),1);
});
test('V6.56 independent source course must belong to the current department',async()=>{
  const db=new DB(),root=db.collection('institutions').doc(inst);
  Course.courseAncestry=async(_tx,_root,_inst,id)=>({...anc,
    department:{recordId:id==='prior_course'?'outside_department':'dep_1'},
    course:{...anc.course,recordId:id}});
  assert.equal(await db.runTransaction(tx=>Access.sourcePassed(tx,root,
    anc.course,{type:'course',id:'prior_course',minScore:100},student,cohort,
    {enrollmentRecordId:'enrollment_1'})),false);
});
