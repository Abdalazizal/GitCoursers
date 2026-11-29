'use strict';
const C=require('./academy_backup_write_grant_contract.cjs');
const ref=(root,uid)=>root.collection('academy_backup_write_grants').doc(uid);
async function read(tx,root,uid){const snap=await tx.get(ref(root,uid));return snap.exists?C.validate(snap.data(),root.id,uid):null;}
async function manage({db,auth,input,lookupUser,verifyActor,timestamp,clock=Date.now}){
 const p=C.request(auth,input);await verifyActor(auth);if(p.action==='grant'&&!C.eligible(await lookupUser(p.uid),p.uid,p.institutionId))throw Error('permission_denied');
 const root=db.collection('institutions').doc(p.institutionId);
 return db.runTransaction(async tx=>{
  if(!(await tx.get(root)).exists)throw Error('invalid_grant_institution');
  const prior=await read(tx,root,p.uid),now=clock();
  if(p.action==='get'){await verifyActor(auth);return {grant:prior,active:C.active(prior,now)};}
  if((prior?.revision??0)!==p.expectedRevision||p.action==='revoke'&&!prior?.active)throw Error('backup_write_grant_conflict');
  const row=C.validate(C.seal({schema:1,institutionId:root.id,uid:p.uid,scope:C.scope,revision:p.expectedRevision+1,active:p.action==='grant',issuedAtMs:now,expiresAtMs:now+(p.action==='grant'?p.days*C.DAY:0),actor:auth.uid,reason:p.reason.trim()}),root.id,p.uid);
  // Recheck live identity before committing. Grant itself and the protected
  // operation share the same Firestore transaction conflict boundary.
  await verifyActor(auth);
  if(p.action==='grant'&&!C.eligible(await lookupUser(p.uid),p.uid,p.institutionId))throw Error('permission_denied');
  await verifyActor(auth);
  tx.set(ref(root,p.uid),row);tx.create(ref(root,p.uid).collection('history').doc(String(row.revision)),row);
  tx.create(db.collection('foundation_audit').doc(),{action:'backup_write_grant_'+p.action,institutionId:root.id,actor:auth.uid,targetUid:p.uid,revision:row.revision,reason:row.reason,createdAt:timestamp()});
  return {grant:row,active:C.active(row,now)};
 });
}
module.exports={ref,read,manage};
