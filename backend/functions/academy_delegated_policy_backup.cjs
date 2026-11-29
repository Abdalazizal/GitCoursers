'use strict';
const C=require('./academy_backup_write_grant_contract.cjs'),S=require('./academy_backup_write_grant_store.cjs');
const B=require('./academy_institution_policy_bundle.cjs'),I=require('./academy_institution_participation_policy.cjs');
const L=require('./academy_training_assignments_logic.cjs');
async function run({db,auth,input,verifyActor,timestamp,clock=Date.now}){
 if(!I.exact(input,['institutionId']))throw Error('invalid_delegated_backup_request');
 const institution=C.inst(input.institutionId);L.member(auth,institution,['admin']);if(auth.token.platformRoot===true)throw Error('permission_denied');
 await verifyActor(auth);const root=I.rootFor(db,institution);
 const r=await B.createSnapshot({db,root,actor:auth.uid,schema:2,timestamp,now:clock(),guard:async(tx,root)=>{
  if(!(await tx.get(root)).exists)throw Error('permission_denied');
  const grant=await S.read(tx,root,auth.uid);await verifyActor(auth);
  if(!C.active(grant,clock()))throw Error('permission_denied');
  return grant;
 },finalGuard:async grant=>{await verifyActor(auth);if(!C.active(grant,clock()))throw Error('permission_denied');}});
 // Do not disclose the backed up configuration itself to the delegate.
 return {id:r.backup.id,existing:r.existing,schema:r.backup.schema};
}
module.exports={run};
