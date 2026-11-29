'use strict';
const Q=require('./academy_recommendation_quota.cjs'),R=require('./academy_recommendation_saved_record.cjs');
const ref=(root,uid)=>root.collection('academy_recommendation_saved').doc(Q.key(uid));
const decode=(s,inst,uid)=>s.exists?R.validate(s.data(),inst,uid):null;
async function read(tx,root,uid){return decode(await tx.get(ref(root,uid)),root.id,uid);}
// For jobs created before V6.171, begin preserving at the next committed step.
function prepare(oldSaved,oldJob,next,items,now,policy){const base=oldSaved??R.create(oldJob.institutionId,oldJob.studentUid,oldJob,now,policy.retentionDays);return R.validate(R.append(base,next,items,now),oldJob.institutionId,oldJob.studentUid);}
module.exports={ref,decode,read,prepare};
