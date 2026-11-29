'use strict';
const Q=require('./academy_recommendation_quota.cjs'),R=require('./academy_recommendation_auto_record.cjs');
const ref=(root,uid)=>root.collection('academy_recommendation_auto').doc(Q.key(uid));
const decode=(s,inst,uid)=>s.exists?R.validate(s.data(),inst,uid):null;
async function read(tx,root,uid){return decode(await tx.get(ref(root,uid)),root.id,uid);}
function expected(r,p){if((r?.revision??0)!==p.expectedRevision)throw Error('recommendation_auto_conflict');}
async function updateFailure({db,root,row,now,outcome}){return db.runTransaction(async tx=>{const current=await read(tx,root,row.studentUid);if(!current||current.digest!==row.digest||!current.enabled)return false;tx.set(ref(root,row.studentUid),R.failure(current,now(),outcome));return true;});}
module.exports={ref,decode,read,expected,updateFailure};
