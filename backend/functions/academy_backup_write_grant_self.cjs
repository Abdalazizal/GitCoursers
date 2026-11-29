'use strict';
const C=require('./academy_backup_write_grant_contract.cjs');
const R=require('./academy_backup_write_grant_registry.cjs');
const {exact}=require('./academy_institution_participation_policy.cjs');
const {member}=require('./academy_training_assignments_logic.cjs');
// Only the caller's status, never reasons, actor IDs, or policy contents.
async function run({db,auth,input,verifyActor,clock=Date.now}){
 if(!exact(input,['institutionId']))throw Error('invalid_backup_grant_self_request');
 const institutionId=C.inst(input.institutionId);member(auth,institutionId,['admin']);if(auth.token.platformRoot===true)throw Error('permission_denied');
 await verifyActor(auth);const root=db.collection('institutions').doc(institutionId);
 if(!(await root.get()).exists)throw Error('permission_denied');
 const uid=C.uid(auth.uid),snap=await root.collection('academy_backup_write_grants').doc(uid).get(),now=R.clockValue(clock),row=snap.exists?C.validate(snap.data(),institutionId,uid):null;
 await verifyActor(auth);
 return {scope:'own_backup_write_grant',institutionId,uid,observedAtMs:now,status:row?R.status(row,now):'missing',revision:row?.revision??0,expiresAtMs:row?.expiresAtMs??null};
}
module.exports={run};
