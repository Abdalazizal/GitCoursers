'use strict';
const {txAll}=require('./tx_all.cjs');
const {createHash}=require('node:crypto');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const hash=value=>createHash('sha256').update(JSON.stringify(value)).digest('hex');
const validId=v=>typeof v==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(v)&&!/^__.*__$/.test(v);
const validNotificationId=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
function collection(db,uid){return db.collection(`foundation_incident_notifications/${hash(uid)}/items`);}
function appendEscalation(tx,db,id,row,timestamp){
 const recipientUid=row.ownerUid??row.createdBy;
 // Legacy records without a valid recipient still escalate, but cannot be routed.
 if(!validId(recipientUid))return false;
 const notificationId=hash([id,row.revision,recipientUid]);
 tx.create(collection(db,recipientUid).doc(notificationId),{notificationId,recipientUid,incidentId:id,sourceRevision:row.revision,source:row.escalationSource,createdAtMs:row.escalatedAtMs,dueAtMs:row.dueAtMs,status:'unread',readAtMs:null,createdAt:timestamp()});
 return true;
}
function publicRow(row,id,uid){
 if(!row||row.notificationId!==id||row.recipientUid!==uid||!validId(row.incidentId)||!Number.isSafeInteger(row.sourceRevision)||row.sourceRevision<1||id!==hash([row.incidentId,row.sourceRevision,uid])||!['manual','automatic'].includes(row.source)||!Number.isSafeInteger(row.createdAtMs)||!Number.isSafeInteger(row.dueAtMs)||row.dueAtMs<1||row.createdAtMs<row.dueAtMs||!['unread','read'].includes(row.status)||(row.status==='unread'?row.readAtMs!==null:!Number.isSafeInteger(row.readAtMs)||row.readAtMs<row.createdAtMs))throw Error('invalid_incident_notification_integrity');
 const {notificationId,incidentId,sourceRevision,source,createdAtMs,dueAtMs,status,readAtMs}=row;return {notificationId,incidentId,sourceRevision,source,createdAtMs,dueAtMs,status,readAtMs};
}
async function list({db,auth,input}){
 const uid=assertRoot(auth);if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['limit','cursor','status','summary'].includes(k)))throw Error('invalid_incident_notification_input');
 const limit=input.limit??20,cursor=input.cursor??null,status=input.status??null;
 if((status!==null&&!['unread','read'].includes(status))||(input.summary!==undefined&&typeof input.summary!=='boolean'))throw Error('invalid_incident_notification_input');
 if(!Number.isInteger(limit)||limit<1||limit>50||(cursor!==null&&!validNotificationId(cursor)))throw Error('invalid_incident_notification_cursor');
 const col=collection(db,uid);let query=(status?col.where('status','==',status):col).orderBy('createdAtMs','desc').limit(limit+1);
 if(cursor){const snap=await col.doc(cursor).get();if(!snap.exists)throw Error('invalid_incident_notification_cursor');const item=publicRow(snap.data(),cursor,uid);if(status&&item.status!==status)throw Error('invalid_incident_notification_cursor');query=query.startAfter(snap);}
 const result=await query.get(),docs=result.docs.slice(0,limit);
 const response={notifications:docs.map(d=>publicRow(d.data(),d.id,uid)),nextCursor:result.size>limit?docs.at(-1).id:null};
 if(input.summary===true){const [all,unread]=await txAll([col.count().get(),col.where('status','==','unread').count().get()]);response.summary={total:all.data().count,unread:unread.data().count,scope:'whole_inbox_non_atomic_counts'};}
 return response;
}
async function markRead({db,auth,input,now=Date.now,timestamp}){
 const uid=assertRoot(auth);if(!input||Object.keys(input).length!==1||!validNotificationId(input.notificationId))throw Error('invalid_incident_notification_input');
 const ref=collection(db,uid).doc(input.notificationId);
 return db.runTransaction(async tx=>{const snap=await tx.get(ref);if(!snap.exists)throw Error('invalid_incident_notification_id');const row=snap.data(),current=publicRow(row,ref.id,uid);if(current.status==='read')return {notification:current};
 const next={...row,status:'read',readAtMs:Math.max(now(),row.createdAtMs)};tx.set(ref,next);
 tx.create(db.collection('foundation_audit').doc(),{actor:uid,action:'incident_notification_read',target:ref.id,createdAt:timestamp()});return {notification:publicRow(next,ref.id,uid)};});
}
async function markManyRead({db,auth,input,now=Date.now,timestamp}){
 const uid=assertRoot(auth);if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==1||!Array.isArray(input.notificationIds)||input.notificationIds.length<1||input.notificationIds.length>50||!input.notificationIds.every(validNotificationId)||new Set(input.notificationIds).size!==input.notificationIds.length)throw Error('invalid_incident_notification_input');
 const col=collection(db,uid);return db.runTransaction(async tx=>{
  const rows=[];for(const id of input.notificationIds){const ref=col.doc(id),snap=await tx.get(ref);if(!snap.exists)throw Error('invalid_incident_notification_id');const row=snap.data();publicRow(row,id,uid);rows.push({ref,row});}
  const result=[];let updated=0;for(const {ref,row} of rows){if(row.status==='read'){result.push(publicRow(row,ref.id,uid));continue;}
   const next={...row,status:'read',readAtMs:Math.max(now(),row.createdAtMs)};result.push(publicRow(next,ref.id,uid));tx.set(ref,next);tx.create(db.collection('foundation_audit').doc(),{actor:uid,action:'incident_notification_read',target:ref.id,createdAt:timestamp()});updated++;}
  return {notifications:result,updated};
 });
}
// Bounded next batch, selected inside the transaction; no client-provided recipient or IDs.
async function markNextRead({db,auth,input,now=Date.now,timestamp}){
 const uid=assertRoot(auth);if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==1||!Number.isSafeInteger(input.limit)||input.limit<1||input.limit>50)throw Error('invalid_incident_notification_input');
 const col=collection(db,uid);return db.runTransaction(async tx=>{
  const snap=await tx.get(col.where('status','==','unread').orderBy('createdAtMs','desc').limit(input.limit));
  const rows=snap.docs.map(d=>({ref:col.doc(d.id),row:d.data(),current:publicRow(d.data(),d.id,uid)}));
  for(const {ref,row,current} of rows){if(current.status!=='unread')throw Error('invalid_incident_notification_integrity');const next={...row,status:'read',readAtMs:Math.max(now(),row.createdAtMs)};publicRow(next,ref.id,uid);tx.set(ref,next);tx.create(db.collection('foundation_audit').doc(),{actor:uid,action:'incident_notification_read',target:ref.id,createdAt:timestamp()});}
  return {updated:rows.length};
 });
}
module.exports={appendEscalation,collection,publicRow,list,markRead,markManyRead,markNextRead};
