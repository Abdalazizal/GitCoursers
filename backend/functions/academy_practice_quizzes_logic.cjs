'use strict';
/** Voluntary formative quizzes, never official marks or course completion. */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const QUIZ=/^qz_[A-Za-z0-9_-]{22}$/;
const STATUSES=new Set(['draft','submitted','published','rejected','revoked']);
const MAX_QUESTIONS=8;
function profile(input){
  const title=input.title,description=input.description??'',
    maxAttempts=input.maxAttempts??2,dueOn=L.date(input.dueOn??''),questions=input.questions;
  if(typeof title!=='string'||title.trim().length<3||title.length>140||
    typeof description!=='string'||description.length>1200||
    !Number.isSafeInteger(maxAttempts)||maxAttempts<1||maxAttempts>3||
    !Array.isArray(questions)||questions.length<2||questions.length>MAX_QUESTIONS)
    throw new Error('invalid_quiz_profile');
  const clean=questions.map((q)=>{
    if(!q||typeof q!=='object'||Array.isArray(q)||
      typeof q.prompt!=='string'||q.prompt.trim().length<6||q.prompt.length>350||
      !Array.isArray(q.options)||q.options.length<2||q.options.length>4||
      !q.options.every(o=>typeof o==='string'&&o.trim().length>0&&o.length<=150)||
      new Set(q.options.map(o=>o.trim().toLowerCase())).size!==q.options.length||
      !Number.isSafeInteger(q.correctIndex)||q.correctIndex<0||
      q.correctIndex>=q.options.length)throw new Error('invalid_quiz_question');
    return {prompt:q.prompt.trim(),options:q.options.map(o=>o.trim()),correctIndex:q.correctIndex};
  });
  return {title:title.trim(),description:description.trim(),maxAttempts,dueOn,questions:clean};
}
function quizId(value){return L.identifier(value,QUIZ);}
function expectQuiz(row,id,inst){
  if(!row||row.quizId!==id||row.institutionId!==inst||
    !STATUSES.has(row.status)||!Number.isSafeInteger(row.revision)||row.revision<1||
    !L.UID.test(row.ownerUid||'')||!L.ID.test(row.lessonId||''))
    throw new Error('quiz_integrity_failed');
  // Reject damaged/malicious persisted answer keys; even admin reads fail closed.
  profile(row);
  return row;
}
function questionPublic(q){return {prompt:q.prompt,options:q.options};}
function quizPublic(row,staff=false){return {quizId:row.quizId,lessonId:row.lessonId,
  title:row.title,description:row.description,revision:row.revision,
  status:row.status,ownerUid:row.ownerUid,dueOn:row.dueOn,
  maxAttempts:row.maxAttempts,questions:row.questions.map(staff?(q)=>({...q}):questionPublic)};}
function choices(input,questions){
  if(!Array.isArray(input)||input.length!==questions.length||
    input.some((n,i)=>!Number.isSafeInteger(n)||n<0||n>=questions[i].options.length))
    throw new Error('invalid_quiz_answers');
  return input;
}
function score(input,questions){
  const selected=choices(input,questions);
  const correct=selected.filter((choice,index)=>choice===questions[index].correctIndex).length;
  return {correct,total:questions.length,percentage:Math.round(100*correct/questions.length)};
}
function attemptId(id,uid){quizId(id);L.identifier(uid,L.UID);
  return 'qa_'+createHash('sha256').update(`${id}\0${uid}`).digest('hex').slice(0,48);
}
function attemptPublic(row){if(!row)return null;
  return {attemptId:row.attemptId,quizId:row.quizId,studentUid:row.studentUid,
    revision:row.revision,count:row.count,bestPercentage:row.bestPercentage,
    history:row.history.map(x=>({...x}))};
}
module.exports={profile,quizId,expectQuiz,quizPublic,choices,score,attemptId,
  attemptPublic,MAX_QUESTIONS,QUIZ};
