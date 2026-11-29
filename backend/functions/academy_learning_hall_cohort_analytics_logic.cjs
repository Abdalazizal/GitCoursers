'use strict';
/** Cohort playback analytics. Private, non-official observations only.
 * Input must be server-authorized enrollment and playback records, never client counts.
 * This module performs no database reads or permission checks by itself.
 */
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const HASH=/^[a-f0-9]{64}$/;
function summarize({enrolledStudentIds,playbackRecords,lessonId,cohortId,assetSha256,minimumGroupSize=5}){
 if(!ID.test(lessonId||'')||(cohortId!==undefined&&!ID.test(cohortId))||(assetSha256!==undefined&&!HASH.test(assetSha256))||!Array.isArray(enrolledStudentIds)||!Array.isArray(playbackRecords)||
  !Number.isSafeInteger(minimumGroupSize)||minimumGroupSize<2||minimumGroupSize>100||
  enrolledStudentIds.length>100000||playbackRecords.length>200000)throw Error('invalid_analytics_input');
 const enrolled=new Set();
 for(const id of enrolledStudentIds){if(typeof id!=='string'||!ID.test(id))throw Error('invalid_enrollment_id');enrolled.add(id)}
 const last=new Map();
 for(const row of playbackRecords){
  if(!row||typeof row!=='object'||row.lessonId!==lessonId||
   (cohortId!==undefined&&row.cohortId!==cohortId)||
   (assetSha256!==undefined&&row.assetSha256!==assetSha256)||typeof row.ownerUid!=='string'||!ID.test(row.ownerUid)||
   !row.checkpoint||row.scope!=='unverified_private_playback')throw Error('invalid_playback_record');
  if(!enrolled.has(row.ownerUid))continue;
  const c=row.checkpoint;
  if(c.studentId!==row.ownerUid||c.lessonId!==lessonId||
   (assetSha256!==undefined&&c.assetSha256!==assetSha256)||
   (row.assetSha256!==undefined&&c.assetSha256!==row.assetSha256)||
   !Number.isSafeInteger(c.positionMs)||
   !Number.isSafeInteger(c.durationMs)||c.durationMs<=0||c.durationMs>86400000||
   c.positionMs<0||c.positionMs>c.durationMs||!Number.isSafeInteger(c.updatedAtMs)||c.updatedAtMs<0)
   throw Error('invalid_playback_record');
  if(c.updatedAtMs>Date.now()+300000)throw Error('future_playback_timestamp');
  const old=last.get(row.ownerUid);
  if(!old||c.updatedAtMs>old.updatedAtMs||(c.updatedAtMs===old.updatedAtMs&&c.positionMs>old.positionMs))last.set(row.ownerUid,c);
 }
 const population=enrolled.size;
 // Do not release small cohort metrics, including zero or low denominators.
 if(population<minimumGroupSize)return {scope:'private_non_official_cohort',suppressed:true,minimumGroupSize};
 let started=0,nearEnd=0,positionRatioTotal=0;
 for(const c of last.values()){
  if(c.positionMs>0)started++;
  if(c.positionMs/c.durationMs>=0.9)nearEnd++;
  positionRatioTotal+=c.positionMs/c.durationMs;
 }
 return {scope:'private_non_official_cohort',suppressed:false,denominator:population,
  observedStudents:last.size,startedStudents:started,nearEndStudents:nearEnd,
  startedPercent:Math.round(started/population*10000)/100,
  nearEndPercent:Math.round(nearEnd/population*10000)/100,
  meanObservedPositionPercent:last.size?Math.round(positionRatioTotal/last.size*10000)/100:0,
  limitations:'Private playback bookmarks are not proof of attendance, completion, learning, or mastery.'};
}
module.exports={summarize};
