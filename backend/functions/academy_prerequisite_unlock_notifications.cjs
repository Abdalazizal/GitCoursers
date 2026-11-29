'use strict';
/** Opt-in server-verified in-app unlock notifications. No speculative push,
 * client-provided grades, or unvalidated enrollment claims.
 */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const Receipt=require('./academy_prerequisite_receipt.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const T=require('./academy_training_assignments_transaction.cjs');
const Access=require('./academy_prerequisite_access.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const N=require('./academy_learning_inbox_logic.cjs');
const PERIOD=10*60*1000;
function id(inst,course,cohort,uid,type,target){
  return 'pru_'+createHash('sha256').update(JSON.stringify([inst,course,cohort,uid,type,target])).digest('hex').slice(0,48);
}
function check(row,key,root){
  if(!row||row.subscriptionId!==key||row.institutionId!==root.id||
    row.subscriptionId!==id(root.id,row.courseId,row.cohortId,row.studentUid,
      row.targetType,row.targetId)||!['armed','delivered','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.policyRevision)||row.policyRevision<1||
    !Number.isSafeInteger(row.nextCheckAt)||row.nextCheckAt<0)
    throw Error('prerequisite_unlock_subscription_corrupt');
  return row;
}
async function read(tx,root,key){
  const snap=await tx.get(root.collection('academy_prerequisite_unlock_subscriptions').doc(key));
  if(!snap.exists)return null;
  const row=check(snap.data(),key,root),receipt=await tx.get(
    root.collection('academy_prerequisite_unlock_audit').doc(`${key}_r${row.revision}`));
  if(!receipt.exists||receipt.data()?.recordId!==key||receipt.data()?.revision!==row.revision||
    receipt.data()?.digest!==Receipt.digest(row))throw Error('prerequisite_unlock_audit_failed');
  return row;
}
function write(tx,root,old,next,stamp,action,actor){
  const collection=root.collection('academy_prerequisite_unlock_subscriptions');
  if(old)tx.set(collection.doc(next.subscriptionId),{...next,createdAt:old.createdAt,updatedAt:stamp()});
  else tx.create(collection.doc(next.subscriptionId),{...next,createdAt:stamp(),updatedAt:stamp()});
  tx.create(root.collection('academy_prerequisite_unlock_audit').doc(
    `${next.subscriptionId}_r${next.revision}`),{
    recordId:next.subscriptionId,revision:next.revision,digest:Receipt.digest(next),
    action,actorUid:actor,at:stamp()});
}
function studentAuth(inst,uid){return {uid,token:{institutionId:inst,role:'student',email_verified:true}};}
async function run({db,input,auth,serverTimestamp=()=>null,now=()=>new Date()}){
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId),
    cohortId=L.identifier(input.cohortId),targetType=input.targetType,
    targetId=L.identifier(input.targetId);
  L.member(auth,inst,['student']);
  if(!['lesson','unit','course'].includes(targetType))throw Error('invalid_prerequisite_target');
  const action=input.action;
  if(!['unlockSubscribe','unlockStatus','unlockCancel'].includes(action))
    throw Error('invalid_prerequisite_unlock_action');
  const root=db.collection('institutions').doc(inst),key=id(inst,courseId,cohortId,
    auth.uid,targetType,targetId),at=now().getTime();
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    const proof=(await T.learner(tx,{root},auth,anc,cohortId,
      {readOnlyEligibilityPreview:true})).proof;
    const old=await read(tx,root,key);
    if(action==='unlockStatus')return {item:old?{status:old.status,revision:old.revision,
      policyId:old.policyId,targetId,delivery:'private_in_app_only'}:null};
    L.revision(input.expectedRevision,old?.revision||0);
    if(action==='unlockCancel'){
      if(!old||old.status!=='armed')throw Error('prerequisite_unlock_not_armed');
      const next={...old,status:'cancelled',revision:old.revision+1,nextCheckAt:0};
      write(tx,root,old,next,serverTimestamp,'cancel',auth.uid);
      return {status:next.status,revision:next.revision};
    }
    if(old?.status==='armed')throw Error('prerequisite_unlock_already_subscribed');
    const active=await Access.activePolicy(tx,root,courseId,targetType,targetId,cohortId);
    if(!active||active.effect==='advisory')throw Error('prerequisite_unlock_not_blocked');
    const evaluation=await Access.evaluateTarget(tx,root,anc.course,targetType,
      targetId,auth.uid,cohortId,proof,now());
    if(evaluation.allowed)throw Error('prerequisite_unlock_not_blocked');
    const next={subscriptionId:key,institutionId:inst,courseId,cohortId,
      studentUid:auth.uid,targetType,targetId,policyId:active.policyId,
      policyRevision:active.revision,enrollmentRecordId:proof.enrollmentRecordId,
      status:'armed',revision:(old?.revision||0)+1,nextCheckAt:at,
      createdOn:now().toISOString().slice(0,10)};
    write(tx,root,old,next,serverTimestamp,'subscribe',auth.uid);
    return {status:'armed',revision:next.revision,delivery:'verified_private_in_app_notification'};
  });
}
async function processOne({db,ref,user,serverTimestamp=()=>null,now=()=>new Date()}){
  const root=ref?.parent?.parent;
  if(!root||root.parent?.id!=='institutions'||
    ref.parent.id!=='academy_prerequisite_unlock_subscriptions')
    throw Error('prerequisite_unlock_location_invalid');
  const at=now().getTime();
  return db.runTransaction(async tx=>{
    const row=await read(tx,root,ref.id);
    if(!row||row.status!=='armed'||row.nextCheckAt>at)return 'skipped';
    let state='armed',deliver=false;
    if(!user||user.uid!==row.studentUid||user.disabled||!user.emailVerified||
      user.customClaims?.role!=='student'||user.customClaims?.institutionId!==root.id){
      state='cancelled';
    }else{
      const auth=studentAuth(root.id,row.studentUid);
      try{
        const anc=await Course.courseAncestry(tx,root,root.id,row.courseId);
        const proof=(await T.learner(tx,{root},auth,anc,row.cohortId,
          {readOnlyEligibilityPreview:true})).proof;
        if(proof.enrollmentRecordId!==row.enrollmentRecordId){state='cancelled';}
        else{
          const active=await Access.activePolicy(tx,root,row.courseId,row.targetType,
            row.targetId,row.cohortId);
          if(!active||active.policyId!==row.policyId||
            active.revision!==row.policyRevision){state='cancelled';}
          else{
            const check=await Access.evaluateTarget(tx,root,anc.course,row.targetType,
              row.targetId,row.studentUid,row.cohortId,proof,now());
            if(check.allowed){state='delivered';deliver=true;}
          }
        }
      }catch(e){
        if(['program_admission_required','active_course_enrollment_required',
          'course_ancestor_not_published'].includes(e.message))state='cancelled';
        else throw e;
      }
    }
    const next={...row,status:state,revision:row.revision+1,
      nextCheckAt:state==='armed'?at+PERIOD:0};
    write(tx,root,row,next,serverTimestamp,state==='delivered'?'deliver':state==='armed'?'poll':'cancel',
      'system_scheduler');
    if(deliver)N.append(tx,root,{recordId:next.subscriptionId,
      revision:next.revision,courseId:row.courseId,
      lessonId:row.targetType==='lesson'?row.targetId:null,cohortId:row.cohortId},
      'prerequisiteUnlocked',row.studentUid,'system_scheduler',serverTimestamp,
      now().toISOString().slice(0,10));
    return state;
  });
}
async function tick({db,fetchUser,now=()=>new Date(),serverTimestamp=()=>null,max=10,log=()=>{}}){
  const results={selected:0,delivered:0,armed:0,cancelled:0,failed:0};
  const docs=await db.collectionGroup('academy_prerequisite_unlock_subscriptions')
    .where('status','==','armed').where('nextCheckAt','<=',now().getTime())
    .orderBy('nextCheckAt').limit(max).get();
  results.selected=docs.size;
  for(const doc of docs.docs){try{
    const row=check(doc.data(),doc.id,doc.ref.parent.parent),
      state=await processOne({db,ref:doc.ref,user:await fetchUser(row.studentUid),
        now,serverTimestamp});
    if(Object.hasOwn(results,state))results[state]++;
  }catch(e){results.failed++;log('prerequisite_unlock_delivery_failed',String(e));}}
  return results;
}
module.exports={id,check,read,run,processOne,tick,PERIOD};
