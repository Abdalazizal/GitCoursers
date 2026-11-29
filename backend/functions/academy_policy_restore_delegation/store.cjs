'use strict';
const C=require('./contract.cjs'),G=require('../academy_backup_write_grant_contract.cjs'),I=require('../academy_institution_participation_policy.cjs'),B=require('../academy_institution_policy_bundle.cjs');
const ref=(root,uid)=>root.collection('academy_policy_restore_delegations').doc(uid);
async function read(tx,root,uid){const snap=await tx.get(ref(root,uid));return snap.exists?C.validate(snap.data(),root.id,uid):null;}
function audit(tx,db,row,action,timestamp,actor){tx.create(db.collection('foundation_audit').doc(),{institutionId:row.institutionId,actor,targetUid:row.uid,action:'policy_restore_delegation_'+action,revision:row.revision,backupId:row.backupId,delegationDigest:row.digest,createdAt:timestamp()});}
async function manage({db,auth,input,verifyActor,lookupUser,timestamp,clock=Date.now}){
 const p=C.rootRequest(auth,input),root=I.rootFor(db,p.institutionId);await verifyActor(auth);
 return db.runTransaction(async tx=>{
  if(!(await tx.get(root)).exists)throw Error('permission_denied');const prior=await read(tx,root,p.uid),now=clock();if(!C.clock(now))throw Error('invalid_restore_delegation_clock');
  if(p.action==='get'){await verifyActor(auth);return C.publicView(prior,now);}
  if((prior?.revision??0)!==p.expectedRevision)throw Error('restore_delegation_conflict');
  let body;
  if(p.action==='issue'){
   if(prior?.status==='issued'&&C.status(prior,now)!=='expired')throw Error('restore_delegation_conflict');
   if(!G.eligible(await lookupUser(p.uid),p.uid,p.institutionId))throw Error('permission_denied');
   await B.prepareRestore(tx,db,root,p.backupId,p.expectedDigest);
   body={schema:1,scope:C.scope,institutionId:root.id,uid:p.uid,revision:p.expectedRevision+1,status:'issued',backupId:p.backupId,expectedDigest:p.expectedDigest,issuedBy:auth.uid,issuedAtMs:now,expiresAtMs:now+p.minutes*60000,reason:p.reason.trim(),resolvedAtMs:null,resolvedBy:null};
  }else{
   if(!prior||prior.status!=='issued')throw Error('restore_delegation_conflict');const {digest,...old}=prior;body={...old,status:'revoked',resolvedAtMs:now,resolvedBy:auth.uid};
  }
  await verifyActor(auth);if(p.action==='issue'&&!G.eligible(await lookupUser(p.uid),p.uid,p.institutionId))throw Error('permission_denied');
  const row=C.validate(C.seal(body),root.id,p.uid);tx.set(ref(root,p.uid),row);tx.create(ref(root,p.uid).collection('events').doc(`${row.revision}-${row.status}`),row);audit(tx,db,row,p.action,timestamp,auth.uid);return C.publicView(row,now);
 });
}
async function own({db,auth,input,verifyActor,timestamp,clock=Date.now,execute=false}){
 const p=C.ownRequest(auth,input,execute),root=I.rootFor(db,p.institutionId);await verifyActor(auth);
 return db.runTransaction(async tx=>{
  if(!(await tx.get(root)).exists)throw Error('permission_denied');const row=await read(tx,root,p.uid),now=clock();
  if(!execute){await verifyActor(auth);return C.publicView(row,now);}
  if(!row||row.revision<p.expectedRevision)throw Error('restore_delegation_conflict');
  // A historical consumed grant is evidence only, never another execution.
  if(row.revision>p.expectedRevision||row.status==='consumed'){
   const receipt=await require('./receipt.cjs').consumedReceipt(tx,ref(root,p.uid),p,row);
   await verifyActor(auth);return {...C.publicView(receipt,now),replayed:true};
  }
  if(C.status(row,now)!=='active'||row.digest!==p.approval)throw Error('restore_delegation_conflict');
  const prepared=await B.prepareRestore(tx,db,root,row.backupId,row.expectedDigest);
  await verifyActor(auth);const resolved=clock();if(C.status(row,resolved)!=='active')throw Error('restore_delegation_conflict');
  const {digest,...body}=row,next=C.validate(C.seal({...body,status:'consumed',resolvedAtMs:resolved,resolvedBy:p.uid}),root.id,p.uid);
  B.applyRestore(tx,db,root,prepared,p.uid,row.reason,timestamp,resolved,row);
  tx.set(ref(root,p.uid),next);tx.create(ref(root,p.uid).collection('events').doc(`${row.revision}-consumed`),next);audit(tx,db,next,'consume',timestamp,p.uid);
  return {...C.publicView(next,resolved),replayed:false};
 });
}
module.exports={manage,own,ref};
