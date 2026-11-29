'use strict';
const {txAll}=require('./tx_all.cjs');
// Administrative, aggregate-only, non-official playback analytics.
const {summarize}=require('./academy_learning_hall_cohort_analytics_logic.cjs');
const {member}=require('./academy_training_assignments_logic.cjs');
const {ancestry}=require('./academy_training_assignments_transaction.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const HASH=/^[a-f0-9]{64}$/;
function validate(input){
 if(!input||typeof input!=='object'||Array.isArray(input)||
  Object.keys(input).some(k=>!['institutionId','cohortId','lessonId','assetSha256'].includes(k))||
  ![input.institutionId,input.cohortId,input.lessonId].every(v=>typeof v==='string'&&ID.test(v))||
  typeof input.assetSha256!=='string'||!HASH.test(input.assetSha256))throw Error('invalid_cohort_analytics_request');
 return input;
}
async function runCohortAnalytics({db,auth,input}){
 const r=validate(input);
 member(auth,r.institutionId,['admin']);
 const root=db.collection('institutions').doc(r.institutionId);
 // Verify published lesson ancestry and that the cohort belongs to its department and track.
 const anc=await db.runTransaction(async tx=>ancestry(tx,root,r.institutionId,r.lessonId));
 const cohortSnap=await root.collection('academy_department_records').doc(r.cohortId).get();
 const cohort=cohortSnap.exists?cohortSnap.data():null;
 if(!cohort||cohort.type!=='cohort'||cohort.institutionId!==r.institutionId||
  cohort.recordId!==r.cohortId||cohort.departmentId!==anc.department.recordId||
  cohort.current?.trackId!==anc.track.recordId||cohort.current?.active!==true)
  throw Error('cohort_lesson_mismatch');
 // Bounded reads: fail closed rather than publish partial population percentages.
 const [members,playbacks]=await txAll([
  root.collection('academy_department_memberships').where('departmentId','==',anc.department.recordId)
   .where('cohortId','==',r.cohortId).where('active','==',true).limit(5001).get(),
  root.collection('academy_learning_hall_playback_private').where('cohortId','==',r.cohortId)
   .where('lessonId','==',r.lessonId).where('assetSha256','==',r.assetSha256).limit(5001).get(),
 ]);
 if(members.size>5000||playbacks.size>5000)throw Error('analytics_dataset_too_large');
 const enrolled=[];
 for(const doc of members.docs){
  const row=doc.data();
  if(row.departmentId!==anc.department.recordId||row.cohortId!==r.cohortId||
   row.active!==true||typeof row.studentUid!=='string'||!ID.test(row.studentUid))
   throw Error('analytics_membership_integrity_failed');
  enrolled.push(row.studentUid);
 }
 const rows=playbacks.docs.map(doc=>doc.data());
 const result=summarize({enrolledStudentIds:enrolled,playbackRecords:rows,
  lessonId:r.lessonId,cohortId:r.cohortId,assetSha256:r.assetSha256,minimumGroupSize:5});
 return {...result,lessonId:r.lessonId,cohortId:r.cohortId,
  caveat:'This is a non-official snapshot, not an audited historical roster or proof of learning.'};
}
module.exports={validate,runCohortAnalytics};
