'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const H=require('./academy_lesson_completion_logic.cjs');
const D=require('./academy_learning_notice_digest.cjs');
const N=require('./academy_learning_inbox_logic.cjs');
const F=require('./academy_learning_inbox_filters.cjs');
function writeRead(tx,root,before,uid,serverTimestamp,now){const id=before.notificationId,after={...before,status:'read',revision:before.revision+1,readOn:H.stampDay(now)};tx.set(root.collection('academy_learning_notifications').doc(id),{...after,updatedAt:serverTimestamp()});tx.create(root.collection('academy_learning_notification_audit').doc(`${id}_r${after.revision}`),{recordId:id,revision:after.revision,digest:D.digest(after),action:'read',actorUid:uid,at:serverTimestamp(),schemaVersion:2});return N.publicRow(after);}
async function readMany({db,root,uid,input,verifiedRow,serverTimestamp,now}){F.exact(input,['institutionId','action','items']);if(!Array.isArray(input.items)||input.items.length<1||input.items.length>20)throw Error('invalid_learning_inbox_batch');const seen=new Set();for(const item of input.items){if(!item||typeof item!=='object'||Array.isArray(item)||Object.keys(item).length!==2)throw Error('invalid_learning_inbox_batch');const id=L.identifier(item.notificationId);if(seen.has(id)||!Number.isSafeInteger(item.expectedRevision)||item.expectedRevision<1)throw Error('invalid_learning_inbox_batch');seen.add(id);}
return db.runTransaction(async tx=>{const rows=[];for(const item of input.items){const row=await verifiedRow(tx,root,item.notificationId,uid);L.revision(item.expectedRevision,row.revision);if(row.status!=='unread')throw Error('notification_already_read');rows.push(row);}return {scope:N.SCOPE,items:rows.map(r=>writeRead(tx,root,r,uid,serverTimestamp,now))};});}
module.exports={writeRead,readMany};
