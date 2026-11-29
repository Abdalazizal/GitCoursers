'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const L=require('./academy_foundation_operations_logic.cjs');
async function commitConfig({db,auth,input,kind,timestamp}){
 const actor=assertRoot(auth);
 if(kind!=='release'&&kind!=='integration')throw Error('invalid_config_kind');
 const plan=kind==='release'?L.validateRelease(input,auth):L.validateIntegration(input,auth);
 const target=kind==='release'?plan.channel:plan.service;
 const collection=kind==='release'?'foundation_releases':'foundation_integrations';
 const action=kind==='release'?'release_published':'integration_configured';
 return db.runTransaction(async tx=>{
  const ref=db.collection(collection).doc(target),snap=await tx.get(ref);
  const revision=L.nextConfigRevision(snap.exists?snap.data():null,input.expectedRevision);
  tx.set(ref,{...plan,revision,updatedBy:actor,updatedAt:timestamp()});
  tx.create(db.collection('foundation_audit').doc(),{actor,action,target,revision,createdAt:timestamp()});
  return kind==='release'?{published:true,channel:target,revision}:{updated:true,revision};
 });
}
module.exports={commitConfig};
