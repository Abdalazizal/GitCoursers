'use strict';
/** Institution-scoped examination authoring and validation. No client-side grades are official. */
const crypto=require('node:crypto');
const D=require('./academy_department_enterprise_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const kinds=new Set(['multiple_choice','true_false','short_answer','essay','practical']);
const phases=new Set(['draft','submitted','approved','rejected','cancelled']);
const ensure=(ok,code)=>{if(!ok)throw new Error(code);};
function id(v){ensure(typeof v==='string'&&ID.test(v),'invalid_identifier');return v;}
function text(v,max=240){ensure(typeof v==='string'&&v.trim().length>0&&v.trim().length<=max,'invalid_text');return v.trim();}
function points(v){ensure(Number.isSafeInteger(v)&&v>0&&v<=1000,'invalid_points');return v;}
function questions(rows){
 ensure(Array.isArray(rows)&&rows.length>0&&rows.length<=200,'invalid_question_bank');
 const seen=new Set();
 return rows.map((q)=>{
  ensure(q&&typeof q==='object'&&!Array.isArray(q),'invalid_question');
  id(q.id);ensure(!seen.has(q.id),'duplicate_question');seen.add(q.id);
  ensure(kinds.has(q.kind),'invalid_question_kind');
  const options=q.kind==='multiple_choice'?q.options:null;
  if(q.kind==='multiple_choice') {
   ensure(Array.isArray(options)&&options.length>=2&&options.length<=8,'invalid_options');
   ensure(new Set(options.map(x=>text(x,500))).size===options.length,'duplicate_options');
  }
  return {id:q.id,kind:q.kind,stem:text(q.stem,4000),points:points(q.points),
   outcomeIds:Array.isArray(q.outcomeIds)?[...new Set(q.outcomeIds.map(id))]:[],
   options:q.kind==='multiple_choice'?options.map(x=>text(x,500)):[],
   // A marking rubric is mandatory for non-objective items.
   rubric:q.kind==='short_answer'||q.kind==='essay'||q.kind==='practical'?text(q.rubric,4000):null};
 });
}
function buildExam(input){
 ensure(input&&typeof input==='object','invalid_exam');
 const q=questions(input.questions);
 const maxPoints=q.reduce((n,x)=>n+x.points,0);
 ensure(maxPoints<=10000,'too_many_points');
 ensure(Number.isSafeInteger(input.passPoints)&&input.passPoints>=0&&input.passPoints<=maxPoints,'invalid_pass_policy');
 const start=Date.parse(input.startAt),end=Date.parse(input.endAt);
 ensure(Number.isFinite(start)&&Number.isFinite(end)&&end>start&&end-start<=24*3600*1000,'invalid_exam_window');
 ensure(Array.isArray(input.proctorUids)&&input.proctorUids.length>0&&input.proctorUids.length<=20,'missing_proctor');
 const proctors=input.proctorUids.map(D.assertUid);
 ensure(new Set(proctors).size===proctors.length,'duplicate_proctor');
 const outcomeIds=Array.isArray(input.outcomeIds)?[...new Set(input.outcomeIds.map(id))]:[];
 for(const row of q)ensure(row.outcomeIds.every(x=>outcomeIds.includes(x)),'unknown_outcome');
 ensure(q.some(x=>x.outcomeIds.length>0),'missing_outcome_mapping');
 return {institutionId:id(input.institutionId),departmentId:id(input.departmentId),
  examId:id(input.examId),cohortId:id(input.cohortId),courseId:id(input.courseId),
  title:text(input.title),resourceId:id(input.resourceId),startAt:new Date(start).toISOString(),
  endAt:new Date(end).toISOString(),proctorUids:proctors,questions:q,
  outcomeIds,passPoints:input.passPoints,maxPoints,
  examKind:['quiz','midterm','final','practical'].includes(input.examKind)?input.examKind:'quiz'};
}
function conflicts(exam,others){
 const a=Date.parse(exam.startAt),b=Date.parse(exam.endAt);
 return others.filter(e=>e.examId!==exam.examId&&e.status!=='cancelled'&&
   a<Date.parse(e.endAt)&&Date.parse(e.startAt)<b&&
   (e.resourceId===exam.resourceId||e.cohortId===exam.cohortId||
    e.proctorUids.some(x=>exam.proctorUids.includes(x)))).map(e=>({examId:e.examId,
    sharedResource:e.resourceId===exam.resourceId,sharedCohort:e.cohortId===exam.cohortId,
    sharedProctor:e.proctorUids.some(x=>exam.proctorUids.includes(x))}));
}
function saveDraft(auth,input,before){
 ensure(auth?.uid&&auth.token?.institutionId===input.institutionId&&
  ['teacher','manager','admin'].includes(auth.token?.role),'permission_denied');
 const exam=buildExam(input);
 ensure(Number.isSafeInteger(input.expectedRevision)&&input.expectedRevision>=0,'invalid_revision');
 ensure((before?.revision??0)===input.expectedRevision,'revision_conflict');
 ensure(!before||before.institutionId===exam.institutionId&&before.departmentId===exam.departmentId&&
  before.examId===exam.examId,'immutable_identity');
 ensure(!before||['draft','rejected'].includes(before.status),'exam_locked');
 return {...exam,status:'draft',revision:input.expectedRevision+1,
  editorUid:auth.uid,reviewerUid:null,reason:null};
}
function decide(auth,record,action,expectedRevision,reason){
 ensure(record&&phases.has(record.status),'invalid_record');
 ensure(auth?.uid&&auth.token?.institutionId===record.institutionId,'permission_denied');
 ensure(expectedRevision===record.revision,'revision_conflict');
 ensure(['submit','approve','reject','cancel'].includes(action),'invalid_action');
 if(action==='submit')ensure(['teacher','manager','admin'].includes(auth.token.role)&&
    record.editorUid===auth.uid&&record.status==='draft','permission_denied');
 else ensure(['manager','admin'].includes(auth.token.role)&&record.editorUid!==auth.uid,
    'separation_of_duties');
 if(action==='approve'||action==='reject')ensure(record.status==='submitted','invalid_transition');
 if(action==='cancel')ensure(record.status==='approved','invalid_transition');
 const status={submit:'submitted',approve:'approved',reject:'rejected',cancel:'cancelled'}[action];
 if(action==='reject'||action==='cancel')text(reason,1000);
 return {...record,status,revision:record.revision+1,reviewerUid:action==='submit'?null:auth.uid,
  reason:reason||null};
}
function gradePolicy(exam,marks){
 ensure(exam.status==='approved','unapproved_exam');
 ensure(marks&&typeof marks==='object'&&!Array.isArray(marks),'invalid_marks');
 const allowed=new Set(exam.questions.map(x=>x.id));
 ensure(Object.keys(marks).length===allowed.size,'incomplete_marks');
 let earned=0;
 for(const q of exam.questions){
  const score=marks[q.id];ensure(Number.isSafeInteger(score)&&score>=0&&score<=q.points,'invalid_mark');earned+=score;
 }
 ensure(Object.keys(marks).every(x=>allowed.has(x)),'unknown_question');
 return {earned,maxPoints:exam.maxPoints,passed:earned>=exam.passPoints,
  percent:Number((earned*100/exam.maxPoints).toFixed(2)),
  source:'exam_scoring_preview_not_official_result'};
}
// Firestore can reorder map fields. The commit timestamp is metadata, and is
// replaced on each write; only the logical state is signed for new events.
const digest=D.digestState;

function orderedMap(value){
 if(Array.isArray(value))return value.map(orderedMap);
 if(value&&Object.getPrototypeOf(value)===Object.prototype)
  return Object.fromEntries(Object.keys(value).sort().map(k=>[k,orderedMap(value[k])]));
 return value;
}
const oldDigest=value=>crypto.createHash('sha256').update(JSON.stringify(value)).digest('hex');
function legacyDigestMatches(record,event,previousEvent){
 const {updatedAt,...state}=record;
 // Drafts were constructed in schema order. Subsequent decisions spread a
 // Firestore snapshot, which could be decoded in field order. Their hashes
 // also included the *previous* commit timestamp. Both writes shared that
 // commit timestamp with the previous immutable audit entry.
 const authored={...buildExam(state),status:state.status,revision:state.revision,
  editorUid:state.editorUid,reviewerUid:state.reviewerUid,reason:state.reason};
 const candidates=[state,orderedMap(state)];
 if(digest(authored)===digest(state)) candidates.push(authored);
 if(event.action!=='save'&&previousEvent?.createdAt!=null){
  for(const value of [...candidates]){
   const timed={...value,updatedAt:previousEvent.createdAt};
   candidates.push(timed,orderedMap(timed));
  }
 }
 return candidates.some(value=>oldDigest(value)===event.digest);
}
async function verifyExamAudit(tx,root,record){
 const audits=root.collection('academy_examination_audit');
 const snap=await tx.get(audits.doc(`${record.examId}_r${record.revision}`));
 const event=snap.exists?snap.data():null;
 const action={draft:'save',submitted:'submit',approved:'approve',rejected:'reject',cancelled:'cancel'}[record.status];
 const deciding=['approve','reject','cancel'].includes(action);
 if(!action||!Number.isSafeInteger(record.revision)||record.revision<1||
    !event||event.examId!==record.examId||event.revision!==record.revision||
    event.action!==action||!event.actorUid||
    event.actorUid!==(deciding?record.reviewerUid:record.editorUid)||
    (deciding&&record.editorUid===record.reviewerUid))
  throw new Error('exam_audit_integrity_failed');
 if(event.digestVersion===2){
  if(event.digest===digest(record))return event;
 }else if(event.digestVersion===undefined){
  let previous=null;
  if(action!=='save'){
   const prev=await tx.get(audits.doc(`${record.examId}_r${record.revision-1}`));
   if(!prev.exists||prev.data().digest!==event.priorDigest)
    throw new Error('exam_audit_integrity_failed');
   previous=prev.data();
  }
  if(legacyDigestMatches(record,event,previous))return event;
 }
 throw new Error('exam_audit_integrity_failed');
}
async function assertNoExamAttempts(tx,root,examId){
 const query=root.collection('academy_exam_attempts').where('examId','==',id(examId)).limit(1);
 if((await tx.get(query)).size>0)throw new Error('exam_has_attempts_cannot_cancel');
}
module.exports={assertNoExamAttempts,buildExam,questions,conflicts,saveDraft,decide,gradePolicy,digest,verifyExamAudit};
