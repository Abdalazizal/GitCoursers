'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const Q=require('./academy_practice_quizzes_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const P=require('./academy_practice_quizzes_transaction.cjs');
const {buildActivity}=require('./academy_learning_activity_logic.cjs');

/** Reads only previously committed and independently audited formative evidence.
 * Bounded to the existing 40 assignments + 25 quizzes PER published lesson.
 * The result never writes, and is NOT a lesson/course completion decision. */
async function runLearningActivity({db,auth,input}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>1300||input.action!=='lesson')
    throw new Error('invalid_activity_request');
  const inst=L.identifier(input.institutionId,L.INST);
  L.member(auth,inst,['student']);
  const lessonId=L.identifier(input.lessonId),cohortId=L.identifier(input.cohortId);
  const ctx=T.context(db,inst),quizCtx=P.context(db,inst);
  return db.runTransaction(async tx=>{
    const anc=await T.ancestry(tx,ctx.root,inst,lessonId);
    const enrolled=await T.learner(tx,ctx,auth,anc,cohortId);
    // Query server-side, no unaudited browser-provided progress counters.
    const assignmentDocs=await tx.get(ctx.assignments.where('lessonId','==',lessonId).limit(41));
    const quizDocs=await tx.get(quizCtx.quizzes.where('lessonId','==',lessonId).limit(26));
    if(assignmentDocs.size>40||quizDocs.size>25)throw new Error('activity_items_limit');
    const assignments=[],quizzes=[];
    for(const doc of assignmentDocs.docs){
      const row=L.expectAssignment(doc.data(),doc.id,inst);
      if(row.lessonId!==lessonId)throw new Error('training_assignment_integrity_failed');
      await T.verifyEvent(tx,ctx.audit,doc.id,row);
      if(row.status!=='published')continue;
      const answer=(await T.submissionRow(tx,ctx,doc.id,auth.uid)).row;
      const current=answer&&answer.cohortId===cohortId&&
        answer.enrollmentRecordId===enrolled.proof.enrollmentRecordId?answer:null;
      const status=current?.status||'not_started';
      if(current&&!['submitted','returned','reviewed'].includes(status))
        throw new Error('training_submission_integrity_failed');
      assignments.push({id:doc.id,title:row.title,status,
        attempts:current?.attempts||0,dueOn:row.dueOn});
    }
    for(const doc of quizDocs.docs){
      const row=Q.expectQuiz(doc.data(),doc.id,inst);
      if(row.lessonId!==lessonId)throw new Error('quiz_integrity_failed');
      await P.checkReceipt(tx,quizCtx.audit,doc.id,row);
      if(row.status!=='published')continue;
      const attempt=(await P.attemptRow(tx,quizCtx,doc.id,auth.uid)).row;
      const current=attempt&&attempt.cohortId===cohortId&&
        attempt.enrollmentRecordId===enrolled.proof.enrollmentRecordId?attempt:null;
      quizzes.push({id:doc.id,title:row.title,
        status:current?'attempted':'not_started',attempts:current?.count||0,
        bestPercentage:current?.bestPercentage||0,dueOn:row.dueOn});
    }
    return {lessonId,courseId:anc.course.recordId,cohortId,
      enrollmentVerified:true,...buildActivity(assignments,quizzes)};
  });
}
module.exports={runLearningActivity};
