'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createHash}=require('node:crypto');
const E=require('../functions/academy_examination_logic.cjs');
const {examWindow,readExam}=require('../functions/academy_exam_eligibility.cjs');
const crypt=value=>createHash('sha256').update(JSON.stringify(value)).digest('hex');
const teacher={uid:'teacher',token:{email_verified:true,institutionId:'org1',role:'teacher'}};
const admin={uid:'admin',token:{email_verified:true,institutionId:'org1',role:'admin'}};
const draft=E.saveDraft(teacher,{institutionId:'org1',departmentId:'dept',examId:'x1',
  cohortId:'c1',courseId:'t1',title:'Exam',resourceId:'room',startAt:'2026-11-17T06:00Z',
  endAt:'2026-11-17T07:00Z',proctorUids:['proctor'],expectedRevision:0,passPoints:1,
  outcomeIds:['out1'],questions:[{id:'q1',kind:'essay',outcomeIds:['out1'],
    stem:'Explain your method',rubric:'One point for the explanation.',points:1}]});
const submit=E.decide(teacher,draft,'submit',1);
const approved=E.decide(admin,submit,'approve',2);
const previousTime={_seconds:1780000018,_nanoseconds:123456000};
const finalTime={_seconds:1780001384,_nanoseconds:98000};
function sortFields(value){
 if(Array.isArray(value))return value.map(sortFields);
 if(!value||typeof value!=='object')return value;
 return Object.fromEntries(Object.keys(value).sort().map(k=>[k,sortFields(value[k])]));
}
function fixture(exam,event,previous){
 const root={id:'org1',collection:name=>({doc:id=>name+'/'+id})};
 const docs=new Map([['academy_examinations/x1',exam],['academy_examination_audit/x1_r3',event],
  ['academy_examination_audit/x1_r2',previous]]);
 const tx={get:async key=>({exists:!!docs.get(key),data:()=>structuredClone(docs.get(key))})};
 return {tx,root,examId:'x1',institutionId:'org1'};
}
const event={examId:'x1',actorUid:admin.uid,revision:3,action:'approve'};
test('authenticated exam digest survives nested map reordering and commit timestamps',async()=>{
 const record={...sortFields(approved),updatedAt:finalTime};
 const audit={...event,digestVersion:2,digest:E.digest(approved)};
 assert.equal((await readExam(fixture(record,audit))).title,'Exam');
 await assert.rejects(readExam(fixture({...record,title:'Other'},audit)),/audit_integrity/);
 await assert.rejects(readExam(fixture(record,{...audit,actorUid:teacher.uid})),/audit_integrity/);
 await assert.rejects(readExam(fixture({...record,institutionId:'org2'},audit)),/permission_denied/);
 await assert.rejects(readExam(fixture({...record,status:'submitted'},audit)),/exam_not_approved/);
});
test('legacy V6.09 approval with previous commit timestamp verifies without rewriting the source',async()=>{
 const prior=sortFields({...submit,updatedAt:previousTime});
 const legacyApproval=E.decide(admin,prior,'approve',2);
 const previous={digest:'stored-prior-digest',createdAt:previousTime};
 const audit={...event,digest:crypt(legacyApproval),priorDigest:previous.digest};
 const stored=sortFields({...legacyApproval,updatedAt:finalTime});
 assert.equal((await readExam(fixture(stored,audit,previous))).examId,'x1');
 await assert.rejects(readExam(fixture({...stored,passPoints:0},audit,previous)),/audit_integrity/);
 await assert.rejects(readExam(fixture(stored,audit,{...previous,digest:'other'})),/audit_integrity/);
});
test('historical authored draft hash verifies after Firestore canonical map read order',async()=>{
 const audit={examId:'x1',actorUid:teacher.uid,revision:1,action:'save',digest:crypt(draft)};
 const row={...sortFields(draft),updatedAt:finalTime};
 const tx={get:async()=>({exists:true,data:()=>audit})};
 const root={collection:()=>({doc:id=>id})};
 assert.equal((await E.verifyExamAudit(tx,root,row)).action,'save');
 await assert.rejects(E.verifyExamAudit(tx,root,{...row,extra:true}),/audit_integrity/);
});
test('attendance matches local term date and covers every second, including exclusive midnight',()=>{
 assert.deepEqual(examWindow({startAt:'2026-11-17T20:30:30Z',endAt:'2026-11-17T21:00Z'},'Asia/Aden'),
  {date:'2026-11-17',startMinute:1410,endMinute:1440});
 assert.deepEqual(examWindow({startAt:'2026-11-17T21:00:00Z',endAt:'2026-11-17T21:01:00.001Z'},'Asia/Aden'),
  {date:'2026-11-18',startMinute:0,endMinute:2});
 assert.throws(()=>examWindow({startAt:'2026-11-17T20:30Z',endAt:'2026-11-17T21:01Z'},'Asia/Aden'),
  /single_attendance_window/);
 assert.throws(()=>examWindow(approved,''),/timezone_required/);
});
test('wall-clock discontinuities require distinct attendance windows',()=>{
 assert.throws(()=>examWindow({startAt:'2026-11-01T05:30Z',endAt:'2026-11-01T06:30Z'},
  'America/New_York'),/single_attendance_window/);
});
test('cancellation checks one institution-scoped attempt including an unfinished sitting',async()=>{
 const docs=[];
 const root={collection(name){
  assert.equal(name,'academy_exam_attempts');
  return {where(field,op,value){
   assert.equal(field,'examId');assert.equal(op,'==');
   return {limit(max){assert.equal(max,1);return {value,max};}};
  }};
 }};
 const tx={get:async q=>({size:docs.filter(d=>d.examId===q.value).slice(0,q.max).length})};
 docs.push({examId:'other',status:'submitted'});
 await E.assertNoExamAttempts(tx,root,'x1');
 docs.push({examId:'x1',status:'in_progress'});
 await assert.rejects(E.assertNoExamAttempts(tx,root,'x1'),/exam_has_attempts_cannot_cancel/);
});
