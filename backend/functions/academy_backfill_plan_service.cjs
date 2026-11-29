'use strict';
const C=require('./academy_backfill_plan_contract.cjs'),S=require('./academy_backfill_plan_store.cjs'),A=require('./academy_backfill_plan_advance.cjs'),B=require('./academy_wallet_batch_backfill.cjs');
const Directory=require('./academy_backfill_directory_store.cjs');
const {courseAncestry}=require('./academy_course_progress_transaction.cjs');
async function validateScope(db,p){const root=db.collection('institutions').doc(p.institutionId);await db.runTransaction(async tx=>{const anc=await courseAncestry(tx,root,root.id,p.courseId);const s=await tx.get(root.collection('academy_department_records').doc(p.cohortId));if(!s.exists||!await Directory.verifiedCohort(tx,root,anc,s.data(),p.cohortId))throw Error('invalid_backfill_plan_cohort');});}
async function run({db,auth,input,clock=Date.now,verifyActor,lookupUser,timestamp}){const p=C.request(auth,input),args={db,auth,clock,verifyActor,lookupUser,timestamp};await verifyActor(auth);let row=await S.get(db,p.institutionId,auth.uid),outcome=null;
 if(p.action!=='get'){
  S.expected(row,p);
  if(p.action==='start'){await validateScope(db,p);await verifyActor(auth);row=await S.start({...args,p});}
  else {
   if(!row||S.terminal(row))throw Error('backfill_plan_inactive');
   const now=clock();if(row.expiresAtMs<=now&&!['cancel','recover'].includes(p.action))throw Error('backfill_plan_expired');
   const save=async(next,action,allowExpired=false)=>{await verifyActor(auth);return S.commit({...args,old:row,next,action,allowExpired});};
   if(p.action==='preview')row=await save(await A.preview(args,row),'preview');
   else if(p.action==='skip'){if(row.status!=='pending')throw Error('backfill_plan_not_pending');row=await save(A.advance(row,null,true),'skip');}
   else if(p.action==='cancel'){if(row.status==='executing')throw Error('backfill_plan_executing');row=await save({...row,status:'cancelled',pending:null,leaseUntilMs:null},'cancel',true);}
   else if(p.action==='recover'){if(row.status!=='executing'||row.leaseUntilMs>now)throw Error('backfill_plan_not_recoverable');row=await save({...row,status:'ready',pending:null,leaseUntilMs:null,counts:{...row.counts,recoveries:row.counts.recoveries+1}},'recover',true);}
   else if(p.action==='approve'){
    if(row.status!=='pending')throw Error('backfill_plan_not_pending');
    if(row.pending.students.length===0){row=await save(A.advance(row,null,false),'empty');}
    else {
     row=await save({...row,status:'executing',leaseUntilMs:now+C.LEASE},'lease');const lease=row;
     const result=await B.run({db,auth,lookupUser,verifyActor,timestamp,now:clock(),guard:tx=>S.guard(tx,db,lease,clock),input:{institutionId:row.institutionId,courseId:row.courseId,cohortId:row.cohortId,lessonId:row.lessonId,reason:row.reason,action:'claim',students:row.pending.students}});
     // A stale worker may never advance a recovered plan. Each award transaction checks the same lease.
     if(clock()>=lease.leaseUntilMs)throw Error('backfill_plan_lease_lost');
     outcome={claimed:result.claimed,points:result.points,partial:result.partial,items:result.items};row=await save(A.advance(row,result,false),'approve');
    }
   }
  }
 }
 await verifyActor(auth);return {scope:'institution_backfill_plan',job:C.publicRow(row,clock()),outcome};}
module.exports={run};
