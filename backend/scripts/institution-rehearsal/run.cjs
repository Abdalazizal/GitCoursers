'use strict';
const {guard}=require('./guard.cjs'),{plan}=require('./plan.cjs'),T=require('./target.cjs'),V=require('./firestore-values.cjs'),{sections}=require('../../functions/institution_readiness/registry.cjs');
async function run({db,m,inst,types,target,env,confirmation,approval}){
 guard({target,inst,source:m.sourceProject,env,confirmation});const p=plan(m,inst,types);if(!p.canRehearse||approval!==p.approval)throw Error('recovery_rehearsal_not_approved');
 const root=db.collection('institutions').doc(inst),header=T.header(m,target,p.fingerprint);
 const result=await db.runTransaction(async tx=>{const snap=await tx.get(root);const found=await T.inspect(tx,root,inst,types);
  if(snap.exists){if(!T.headerMatches(snap.data(),header)||!T.exact(found,m.records))throw Error('recovery_rehearsal_target_conflict');return 'existing_verified';}
  if(found.length)throw Error('recovery_rehearsal_target_conflict');
  tx.create(root,header);for(const row of m.records)tx.create(root.collection(sections[row.section].collection).doc(row.id),V.decode(row,types));return 'created';});
 await db.runTransaction(async tx=>{const snap=await tx.get(root);if(!snap.exists||!T.headerMatches(snap.data(),header)||!T.exact(await T.inspect(tx,root,inst,types),m.records))throw Error('recovery_rehearsal_verification_failed');},{readOnly:true});
 return {status:result==='created'?'created_verified':result,targetProject:target,institutionId:inst,fingerprint:p.fingerprint,verifiedRecords:p.records,createdRecords:result==='created'?p.records:0,productionWrites:0};
}
module.exports={run};
