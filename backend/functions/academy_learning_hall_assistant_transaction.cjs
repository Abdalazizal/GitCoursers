'use strict';
const A=require('./academy_learning_hall_assistant_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Prereq=require('./academy_prerequisite_access.cjs');
const Policy=require('./academy_learning_hall_policy_transaction.cjs');
const B=require('./academy_assistant_budget.cjs');
const P=require('./academy_assistant_policy.cjs');
async function access(tx,root,auth,r){
  const anc=await T.ancestry(tx,root,r.institutionId,r.lessonId);
  if(anc.course.recordId!==r.courseId)throw Error('assistant_course_mismatch');
  const {proof}=await T.learner(tx,{root},auth,anc,r.cohortId);
  const prerequisite=await Prereq.evaluateTarget(tx,root,anc.course,'lesson',r.lessonId,
    auth.uid,r.cohortId,proof);
  if(!prerequisite.allowed)throw Error('prerequisite_not_completed');
  const policy=await Policy.getEffective(tx,root,r.institutionId,r.courseId,r.lessonId);
  if(!policy.settings.allowAssistant)throw Error('assistant_disabled_by_policy');
  return {lesson:anc.lesson,proof};
}
async function runLearningHallAssistant({db,auth,input,now=()=>new Date(),
  authorize=access,generate=A.provider,apiKey='',model='',local=false,revalidate=async()=>{}}){
  const r=A.request(input);
  L.member(auth,r.institutionId,['student']);
  const root=db.collection('institutions').doc(r.institutionId);
  
  // All authorization + quota updates happen before ANY external request.
  const secured=await db.runTransaction(async tx=>{
    const verified=await authorize(tx,root,auth,r);
    if(!verified?.lesson||!verified.proof?.enrollmentRecordId)
      throw Error('assistant_enrollment_required');
    const citations=A.sourcesFor(verified.lesson,r);
    if(!citations.length)throw Error('assistant_no_relevant_published_text');
    const budget=await B.prepare(tx,root,auth.uid,now(),local);
    budget.write();
    return {citations,lessonRevision:verified.lesson.revision,
      lessonTitle:verified.lesson.title,quota:budget.quota,policyRevision:budget.policy.revision};
  });
  if(local){await revalidate();await db.runTransaction(async tx=>{const policy=await P.readPolicy(tx,root);if(!policy.localEnabled||policy.revision!==secured.policyRevision)throw Error('assistant_policy_changed');const fresh=await authorize(tx,root,auth,r);if(fresh?.lesson?.revision!==secured.lessonRevision||JSON.stringify(A.sourcesFor(fresh.lesson,r))!==JSON.stringify(secured.citations))throw Error('assistant_source_changed');});return {scope:'published_lesson_source_search',mode:r.action,sources:secured.citations,lessonRevision:secured.lessonRevision,lessonTitle:secured.lessonTitle,quota:secured.quota,
    ...(r.action==='summarize'?{extract:A.extractiveSummary(secured.citations)}:{}),
    ...(r.action==='practice'?{prompts:A.reviewPrompts(secured.citations)}:{})};}
  await revalidate();
  await db.runTransaction(async tx=>{const policy=await P.readPolicy(tx,root);if(!policy.externalEnabled||policy.revision!==secured.policyRevision)throw Error('assistant_policy_changed');});
  const answer=await generate({question:r.question||'',sources:secured.citations,mode:r.action,apiKey,model});
  if(typeof answer!=='string'||!answer.trim()||answer.length>5000)
    throw Error('assistant_provider_invalid_response');
  await revalidate();
  await db.runTransaction(async tx=>{
    const policy=await P.readPolicy(tx,root);
    if(!policy.externalEnabled||policy.revision!==secured.policyRevision)throw Error('assistant_policy_changed');
    const fresh=await authorize(tx,root,auth,r);
    if(fresh?.lesson?.revision!==secured.lessonRevision||JSON.stringify(A.sourcesFor(fresh.lesson,r))!==JSON.stringify(secured.citations))throw Error('assistant_source_changed');
  });
  return {answer,mode:r.action,lessonTitle:secured.lessonTitle,lessonRevision:secured.lessonRevision,
    sources:secured.citations,scope:A.SCOPE,
    citationReview:A.citationReview(answer,secured.citations),quota:secured.quota,
    warning:'إجابة مولدة استرشادية، راجع المراجع ولا تعتمد عليها كدرجة أو تقييم رسمي.'};
}
module.exports={access,runLearningHallAssistant};
