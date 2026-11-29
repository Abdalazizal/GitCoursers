'use strict';
const L=require('./academy_curriculum_workspace_logic.cjs');
/** Private local authoring synchronization, NEVER the institutional published catalog. */
async function run({db,auth,input,now=()=>new Date(),serverTimestamp=()=>new Date()}){
  const inst=input.institutionId,uid=L.verifyAuth(auth,inst),action=input.action;
  if(!['pull','push','history','restore'].includes(action))throw Error('workspace_invalid_action');
  const root=db.collection('institutions').doc(inst);
  const head=root.collection('academy_curriculum_workspaces').doc(uid);
  const backups=root.collection('academy_curriculum_workspace_backups');
  const nextHead=root.collection('academy_curriculum_storage_heads').doc(uid);
  if(action==='pull'){
    if((await nextHead.get()).exists)throw Error('workspace_upgrade_required');
    const snap=await head.get();
    if(!snap.exists)return {revision:0,digest:null,bundle:null,workspaceOnly:true};
    const data=snap.data();
    if(data.ownerUid!==uid||data.institutionId!==inst||L.digest(data.bundle)!==data.digest)
      throw Error('workspace_integrity_failed');
    return {revision:data.revision,digest:data.digest,bundle:data.bundle,workspaceOnly:true};
  }
  if(action==='history'){
    if((await nextHead.get()).exists)throw Error('workspace_upgrade_required');
    const snap=await head.get();const rev=snap.exists?snap.data().revision:0;
    if(snap.exists&&(snap.data().ownerUid!==uid||snap.data().institutionId!==inst))throw Error('workspace_integrity_failed');
    return {revision:rev,items:rev?Array.from({length:Math.min(12,rev)},(_,i)=>rev-i):[]};
  }
  const expected=input.expectedRevision;
  if(!Number.isSafeInteger(expected)||expected<0||expected>1000000)throw Error('revision_conflict');
  if(action==='push')L.validateBundle(input.bundle);
  const restoreRevision=input.restoreRevision;
  if(action==='restore'&&(!Number.isSafeInteger(restoreRevision)||restoreRevision<1||restoreRevision>expected))throw Error('workspace_invalid_restore');
  return db.runTransaction(async tx=>{
    if((await tx.get(nextHead)).exists)throw Error('workspace_upgrade_required');
    const existing=await tx.get(head),previous=existing.exists?existing.data():null;
    if(previous&&(previous.ownerUid!==uid||previous.institutionId!==inst||
      !Number.isSafeInteger(previous.revision)||L.digest(previous.bundle)!==previous.digest))
      throw Error('workspace_integrity_failed');
    const revision=previous?.revision||0;
    if(revision!==expected)throw Error('revision_conflict');
    let bundle;
    if(action==='restore'){
      const old=await tx.get(backups.doc(`${uid}_r${restoreRevision}`));
      if(!old.exists||old.data().ownerUid!==uid||old.data().institutionId!==inst||
        L.digest(old.data().bundle)!==old.data().digest)throw Error('workspace_invalid_restore');
      bundle=L.validateBundle(old.data().bundle);
    }else bundle=L.validateBundle(input.bundle);
    const currentDigest=L.digest(bundle);
    if(action==='push'&&previous&&currentDigest===previous.digest)
      return {revision,digest:previous.digest,unchanged:true,workspaceOnly:true};
    const nextRevision=revision+1,timestamp=serverTimestamp();
    const row={ownerUid:uid,institutionId:inst,revision:nextRevision,digest:currentDigest,
      bundle,updatedAt:timestamp,workspaceOnly:true,source:action,
      basedOnRevision:action==='restore'?restoreRevision:revision};
    tx.set(head,row);tx.create(backups.doc(`${uid}_r${nextRevision}`),row);
    return {revision:nextRevision,digest:currentDigest,unchanged:false,workspaceOnly:true};
  });
}
module.exports={run};
