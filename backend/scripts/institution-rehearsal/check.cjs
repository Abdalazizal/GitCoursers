'use strict';
const {guard}=require('./guard.cjs'),{plan}=require('./plan.cjs'),T=require('./target.cjs');
async function check({db,m,inst,types,target,env,confirmation}){
 guard({target,inst,source:m.sourceProject,env,confirmation});const p=plan(m,inst,types);if(!p.canRehearse)throw Error('recovery_rehearsal_not_approved');
 const root=db.collection('institutions').doc(inst),header=T.header(m,target,p.fingerprint);
 return db.runTransaction(async tx=>{const snap=await tx.get(root);const found=await T.inspect(tx,root,inst,types);const matches=snap.exists&&T.headerMatches(snap.data(),header)&&T.exact(found,m.records);return {scope:'emulator_rehearsal_check',targetProject:target,institutionId:inst,fingerprint:p.fingerprint,matches,expectedRecords:p.records,observedRecords:found.length,writes:0};},{readOnly:true});
}
module.exports={check};
