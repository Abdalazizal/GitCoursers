'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const DEFAULT=Object.freeze({revision:0,pointsPerActivity:10,pointsPerLevel:100,firstBadge:true,lessonBadge:true,loadedBadge:true,staleMinutes:30});
const keys=Object.keys(DEFAULT);
function validatePolicy(row){
 const integer=(k,min,max)=>Number.isSafeInteger(row?.[k])&&row[k]>=min&&row[k]<=max;
 if(!integer('revision',0,Number.MAX_SAFE_INTEGER)||!integer('pointsPerActivity',0,100)||!integer('pointsPerLevel',1,10000)||!integer('staleMinutes',5,1440)||!['firstBadge','lessonBadge','loadedBadge'].every(k=>typeof row[k]==='boolean'))throw Error('invalid_foundation_policy');
 return Object.fromEntries(keys.map(k=>[k,row[k]]));
}
function ref(db){return db.collection('foundation_policies').doc('participation_operations');}
function fromSnapshot(snap){return snap.exists?validatePolicy(snap.data()):{...DEFAULT};}
async function savePolicy({db,auth,input,timestamp}){
 const actor=assertRoot(auth);
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!keys.includes(k))||Object.keys(input).length!==keys.length)throw Error('invalid_foundation_policy');
 const requested=validatePolicy(input);
 return db.runTransaction(async tx=>{
  const target=ref(db),before=fromSnapshot(await tx.get(target));
  if(before.revision!==requested.revision||before.revision===Number.MAX_SAFE_INTEGER)throw Error('invalid_foundation_policy_conflict');
  const next={...requested,revision:before.revision+1};
  tx.set(target,{...next,updatedBy:actor,updatedAt:timestamp()});
  tx.create(db.collection('foundation_audit').doc(),{actor,action:'participation_operations_policy_updated',target:'participation_operations',revision:next.revision,before,after:next,createdAt:timestamp()});
  return {policy:next};
 });
}
function recognition(metrics,policy){
 const p=validatePolicy(policy),{participatedActivities:n,publishedActivities:t,lessonsAllActivitiesParticipated:l}=metrics;
 if(![n,t,l].every(v=>Number.isSafeInteger(v)&&v>=0)||n>t||l>n||!Number.isSafeInteger(n*p.pointsPerActivity))throw Error('course_recognition_integrity_failed');
 const points=n*p.pointsPerActivity;
 return {points,level:1+Math.floor(points/p.pointsPerLevel),pointsToNext:p.pointsPerLevel-points%p.pointsPerLevel,badges:[...(p.firstBadge&&n>0?['first_participation']:[]),...(p.lessonBadge&&l>0?['all_activities_in_a_lesson']:[]),...(p.loadedBadge&&t>0&&n===t?['all_loaded_activities']:[])]};
}
module.exports={DEFAULT,validatePolicy,ref,fromSnapshot,savePolicy,recognition};
