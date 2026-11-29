'use strict';
const P=require('./academy_assistant_policy.cjs');
const B=require('./academy_assistant_budget.cjs');
const L=require('./academy_training_assignments_logic.cjs');
async function read({db,auth,input,now=new Date()}){P.exact(input,['institutionId']);const root=P.rootFor(db,input.institutionId);L.member(auth,root.id,['student']);return db.runTransaction(async tx=>{const policy=await P.readPolicy(tx,root),day=B.dayOf(now),external=B.refs(root,auth.uid,day),local=B.refs(root,auth.uid,day,true),e=B.userCount(await tx.get(external.user),auth.uid,day,false),l=B.userCount(await tx.get(local.user),auth.uid,day,true),total=B.usage(await tx.get(external.institution),day);return {policy,dayUtc:day,externalRemaining:policy.externalEnabled?Math.max(0,Math.min(policy.dailyLimit-e,policy.institutionDailyLimit-total.external)):0,localRemaining:policy.localEnabled?Math.max(0,Math.min(policy.localDailyLimit-l,10000-total.local)):0};});}
module.exports={read};
