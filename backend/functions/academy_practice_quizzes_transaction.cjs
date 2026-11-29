'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const Q=require('./academy_practice_quizzes_logic.cjs');
const Wallet=require('./academy_participation_wallet.cjs');
const {ancestry,learner,manager}=require('./academy_training_assignments_transaction.cjs');
function context(db,inst){const root=db.collection('institutions').doc(inst);
  return {root,quizzes:root.collection('academy_practice_quizzes'),
    attempts:root.collection('academy_practice_attempts'),
    audit:root.collection('academy_practice_quiz_audit'),
    attemptAudit:root.collection('academy_practice_attempt_audit')};}
function receipt(tx,collection,id,row,action,auth,stamp){
  tx.create(collection.doc(`${id}_r${row.revision}`),{
    recordId:id,revision:row.revision,digest:L.digest(row),
    action,actorUid:auth.uid,at:stamp(),schemaVersion:1});
}
async function checkReceipt(tx,collection,id,row){
  const snap=await tx.get(collection.doc(`${id}_r${row.revision}`));
  if(!snap.exists||snap.data().digest!==L.digest(row)||
    snap.data().revision!==row.revision||snap.data().recordId!==id)
    throw new Error('practice_audit_integrity_failed');
}
function quizRef(ctx,id){return ctx.quizzes.doc(Q.quizId(id));}
async function quizRow(tx,ctx,id){
  const snap=await tx.get(quizRef(ctx,id));
  const row=Q.expectQuiz(snap.exists?snap.data():null,id,ctx.root.id);
  await checkReceipt(tx,ctx.audit,id,row);
  return row;
}
async function attemptRow(tx,ctx,id,uid){
  const aid=Q.attemptId(id,uid),snap=await tx.get(ctx.attempts.doc(aid));
  if(!snap.exists)return {aid,row:null};
  const row=snap.data();
  if(row.attemptId!==aid||row.quizId!==id||row.studentUid!==uid||
    row.institutionId!==ctx.root.id||!Number.isSafeInteger(row.revision)||
    row.revision<1||row.count!==row.revision||!Array.isArray(row.history)||
    row.history.length!==row.count||row.count>3||row.count<1||
    !row.history.every((entry,index)=>entry.number===index+1&&
      Array.isArray(entry.choices)&&entry.choices.every(Number.isSafeInteger)&&
      Number.isSafeInteger(entry.correct)&&entry.correct>=0&&
      Number.isSafeInteger(entry.total)&&entry.total>=2&&entry.total<=8&&
      entry.correct<=entry.total&&Number.isSafeInteger(entry.percentage)&&
      entry.percentage===Math.round(100*entry.correct/entry.total))||
    row.bestPercentage!==Math.max(...row.history.map(x=>x.percentage)))
    throw new Error('practice_attempt_integrity_failed');
  await checkReceipt(tx,ctx.attemptAudit,aid,row);
  return {aid,row};
}
function clock(now){const d=now();if(!(d instanceof Date)||!Number.isFinite(d.getTime()))
  throw new Error('invalid_server_clock');return d.toISOString().slice(0,10);}
async function runPracticeQuiz({db,input,auth,serverTimestamp,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>19000)throw new Error('invalid_quiz_request');
  const inst=L.identifier(input.institutionId,L.INST),action=input.action;
  if(!['directory','save','submit','approve','reject','revoke','attempt','roster'].includes(action))
    throw new Error('invalid_quiz_action');
  const role=L.member(auth,inst),ctx=context(db,inst),day=clock(now),stamp=serverTimestamp;
  return db.runTransaction(async tx=>{
    if(action==='directory'){
      const lessonId=L.identifier(input.lessonId),anc=await ancestry(tx,ctx.root,inst,lessonId);
      if(role==='student')await learner(tx,ctx,auth,anc,input.cohortId);
      else await manager(tx,ctx,auth,anc);
      const snap=await tx.get(ctx.quizzes.where('lessonId','==',lessonId).limit(26));
      if(snap.size>25)throw new Error('practice_lesson_limit');
      const items=[];
      for(const doc of snap.docs){
        const row=Q.expectQuiz(doc.data(),doc.id,inst);
        await checkReceipt(tx,ctx.audit,doc.id,row);
        if(row.lessonId!==lessonId)throw new Error('quiz_integrity_failed');
        if(role==='student'&&row.status!=='published')continue;
        if(role==='teacher'&&row.ownerUid!==auth.uid)continue;
        const past=role==='student'?(await attemptRow(tx,ctx,doc.id,auth.uid)).row:null;
        items.push({...Q.quizPublic(row,role!=='student'),attempt:Q.attemptPublic(past)});
      }
      return {items,scope:'formative_training_only_not_official',readOnly:role==='student'};
    }
    const id=Q.quizId(input.quizId);
    if(action==='save'){
      const lessonId=L.identifier(input.lessonId),anc=await ancestry(tx,ctx.root,inst,lessonId);
      await manager(tx,ctx,auth,anc);
      const ref=quizRef(ctx,id),snap=await tx.get(ref);
      const previous=snap.exists?Q.expectQuiz(snap.data(),id,inst):null;
      if(previous){
        await checkReceipt(tx,ctx.audit,id,previous);
        if(previous.ownerUid!==auth.uid||previous.lessonId!==lessonId||
          !['draft','rejected'].includes(previous.status))throw new Error('quiz_edit_locked');
      }
      L.revision(input.expectedRevision,previous?.revision||0);
      const data=Q.profile(input);
      const count=await tx.get(ctx.quizzes.where('lessonId','==',lessonId).limit(26));
      if(!previous&&count.size>=25)throw new Error('practice_lesson_limit');
      const next={institutionId:inst,quizId:id,lessonId,...data,
        status:'draft',revision:(previous?.revision||0)+1,ownerUid:auth.uid,reviewerUid:null};
      if(previous)tx.set(ref,{...next,updatedAt:stamp()});
      else tx.create(ref,{...next,createdAt:stamp(),updatedAt:stamp()});
      receipt(tx,ctx.audit,id,next,'save',auth,stamp);
      return {status:next.status,revision:next.revision};
    }
    const previous=await quizRow(tx,ctx,id),anc=await ancestry(tx,ctx.root,inst,previous.lessonId);
    if(['submit','approve','reject','revoke'].includes(action)){
      if(action==='submit'){
        if(previous.ownerUid!==auth.uid)throw new Error('permission_denied');
        await manager(tx,ctx,auth,anc,true,previous.ownerUid);
        if(previous.status!=='draft')throw new Error('invalid_quiz_transition');
      }else{
        if(role!=='admin')throw new Error('permission_denied');
        await manager(tx,ctx,auth,anc);
        if(action==='approve'&&previous.ownerUid===auth.uid)
          throw new Error('separation_of_duties');
        if((action==='revoke'&&previous.status!=='published')||
          (action!=='revoke'&&previous.status!=='submitted'))
          throw new Error('invalid_quiz_transition');
      }
      L.revision(input.expectedRevision,previous.revision);
      const reason=input.reason??'';
      if(typeof reason!=='string'||reason.length>400||
        (['reject','revoke'].includes(action)&&reason.trim().length<10))
        throw new Error('practice_reason_required');
      const next={...previous,revision:previous.revision+1,
        status:action==='submit'?'submitted':action==='approve'?'published':
          action==='reject'?'rejected':'revoked',
        reviewerUid:action==='submit'?previous.reviewerUid:auth.uid,
        reviewReason:reason.trim()};
      if(action==='approve'||action==='revoke')
        await require('./academy_prerequisite_evidence_epoch.cjs').bump(
          tx,ctx.root,'',stamp);
      tx.set(quizRef(ctx,id),{...next,updatedAt:stamp()});
      receipt(tx,ctx.audit,id,next,action,auth,stamp);
      return {status:next.status,revision:next.revision};
    }
    if(action==='attempt'){
      if(previous.status!=='published')throw new Error('practice_not_published');
      const enrolled=await learner(tx,ctx,auth,anc,input.cohortId);
      if(previous.dueOn&&day>previous.dueOn)throw new Error('practice_deadline_passed');
      L.revision(input.expectedQuizRevision,previous.revision);
      const {aid,row}=await attemptRow(tx,ctx,id,auth.uid);
      L.revision(input.expectedRevision,row?.revision||0);
      if((row?.count||0)>=previous.maxAttempts)throw new Error('practice_attempt_limit');
      const graded=Q.score(input.choices,previous.questions),number=(row?.count||0)+1;
      const entry={number,choices:[...input.choices],...graded,submittedOn:day};
      const next={institutionId:inst,attemptId:aid,quizId:id,
        studentUid:auth.uid,cohortId:input.cohortId,
        enrollmentRecordId:enrolled.proof.enrollmentRecordId,
        lessonId:previous.lessonId,revision:(row?.revision||0)+1,count:number,
        bestPercentage:Math.max(row?.bestPercentage||0,graded.percentage),
        history:[...(row?.history||[]),entry]};
      const award=!row?await Wallet.prepareAward({tx,db,root:ctx.root,auth,kind:'quiz',activityId:id,courseId:anc.course.recordId,lessonId:previous.lessonId,evidenceId:aid,evidenceRevision:next.revision,now:now().getTime()}):null;
      // Atomically invalidate all ongoing/completed cohort mastery reports for this course.
      await require('./academy_competency_cohort_transaction.cjs').bumpEvidenceEpoch(
        tx,ctx.root,anc.course.recordId,input.cohortId,stamp);
      Wallet.commitAward(tx,award,stamp);
      const ref=ctx.attempts.doc(aid);
      if(row)tx.set(ref,{...next,updatedAt:stamp()});
      else tx.create(ref,{...next,createdAt:stamp(),updatedAt:stamp()});
      receipt(tx,ctx.attemptAudit,aid,next,'attempt',auth,stamp);
      return {attempt:Q.attemptPublic(next),scope:'formative_training_only_not_official'};
    }
    if(action==='roster'){
      await manager(tx,ctx,auth,anc,true,previous.ownerUid);
      const snap=await tx.get(ctx.attempts.where('quizId','==',id).limit(101));
      if(snap.size>100)throw new Error('practice_roster_page_limit');
      const items=[];
      for(const doc of snap.docs){
        const row=doc.data();
        if(Q.attemptId(id,row.studentUid)!==doc.id||row.quizId!==id||
          row.institutionId!==inst)throw new Error('practice_attempt_integrity_failed');
        await checkReceipt(tx,ctx.attemptAudit,doc.id,row);
        items.push(Q.attemptPublic(row));
      }
      return {items,scope:'formative_training_only_not_official'};
    }
    throw new Error('invalid_quiz_action');
  });
}
module.exports={runPracticeQuiz,context,checkReceipt,attemptRow,quizRow};
