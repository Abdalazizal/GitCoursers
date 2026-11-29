'use strict';
// Administrative entry point: never accept a deletion policy from the caller.
const {member}=require('./academy_training_assignments_logic.cjs');
const {validateRequest,runRetention}=require('./academy_learning_hall_retention_executor.cjs');
const {validatePolicy}=require('./academy_learning_hall_retention_logic.cjs');
const {adapterFor}=require('./academy_learning_hall_retention_firestore.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
async function runRetentionService({db,auth,input,nowMs=Date.now(),adapterFactory=adapterFor}){
 const request=validateRequest(input);
 member(auth,request.institutionId,['admin']);
 if(request.category!=='private_journal')throw Error('retention_category_not_supported');
 if(!Number.isSafeInteger(nowMs)||nowMs<0)throw Error('invalid_retention_time');
 const root=db.collection('institutions').doc(request.institutionId);
 const policySnap=await root.collection('academy_learning_hall_retention_policies').doc('private_journal').get();
 if(!policySnap.exists)throw Error('retention_policy_not_configured');
 const row=policySnap.data();
 if(row.institutionId!==request.institutionId||row.category!==request.category||row.status!=='active'||
   !row.approvedByUid||!ID.test(row.approvedByUid)||!row.approvalReference||!ID.test(row.approvalReference))
   throw Error('retention_policy_not_approved');
 const policy=validatePolicy({category:row.category,retentionDays:row.retentionDays,
  legalHold:row.legalHold,deleteAfterExpiry:row.deleteAfterExpiry,policyVersion:row.policyVersion});
 // Do not permit deletion from an implicitly configured or globally held policy.
 if(request.mode==='execute'&&(policy.legalHold||!policy.deleteAfterExpiry))throw Error('retention_deletion_disabled');
 return runRetention({request,policy,adapter:adapterFactory(db,request.institutionId),nowMs});
}
module.exports={runRetentionService};
