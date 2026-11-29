'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const D=require('./academy_learning_notice_digest.cjs');
const N=require('./academy_learning_inbox_logic.cjs');
const F=require('./academy_learning_inbox_filters.cjs');
const B=require('./academy_learning_inbox_batch.cjs');
async function verifiedRow(tx,root,id,uid){
  const ref=root.collection('academy_learning_notifications').doc(id);
  const doc=await tx.get(ref);
  if(!doc.exists)throw new Error('learning_notification_not_found');
  const row=N.validate(doc.data(),id,root.id,uid);
  const receipt=await tx.get(root.collection('academy_learning_notification_audit')
    .doc(`${id}_r${row.revision}`));
  if(!receipt.exists||receipt.data().recordId!==id||
    receipt.data().revision!==row.revision||!D.matches(row,receipt.data()))
    throw new Error('learning_notification_audit_failed');
  return row;
}
async function runLearningInbox({db,auth,input,serverTimestamp=()=>null,now=()=>new Date()}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>(input.action==='readMany'?5000:700))throw new Error('invalid_learning_inbox_request');
  const inst=L.identifier(input.institutionId,L.INST);
  L.member(auth,inst,['student','teacher','admin']);
  const uid=L.identifier(auth.uid,L.UID),root=db.collection('institutions').doc(inst);
  if(input.action==='filteredPage')return F.page({db,root,uid,input,verifiedRow});
  if(input.action==='counts')return F.counts({root,uid,input});
  if(input.action==='readMany')return B.readMany({db,root,uid,input,verifiedRow,serverTimestamp,now});
  if(input.action==='page'){
    const cursor=input.cursor==null?null:L.identifier(input.cursor);
    return db.runTransaction(async tx=>{
      let q=root.collection('academy_learning_notifications')
        .where('recipientUid','==',uid).orderBy('__name__');
      if(cursor)q=q.startAfter(cursor);
      const snap=await tx.get(q.limit(N.PAGE+1));
      const docs=snap.docs.slice(0,N.PAGE),items=[];
      for(const doc of docs)items.push(N.publicRow(await verifiedRow(tx,root,doc.id,uid)));
      return {items,nextCursor:snap.size>N.PAGE?docs.at(-1).id:null,
        scope:N.SCOPE,pageSize:N.PAGE};
    });
  }
  if(input.action==='read'){
    const id=L.identifier(input.notificationId);
    return db.runTransaction(async tx=>{
      const before=await verifiedRow(tx,root,id,uid);
      L.revision(input.expectedRevision,before.revision);
      if(before.status!=='unread')throw new Error('notification_already_read');
      return {item:B.writeRead(tx,root,before,uid,serverTimestamp,now),scope:N.SCOPE};
    });
  }
  throw new Error('invalid_learning_inbox_action');
}
module.exports={runLearningInbox,verifiedRow};
