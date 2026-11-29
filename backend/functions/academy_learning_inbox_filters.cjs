'use strict';
const {txAll}=require('./tx_all.cjs');
const N=require('./academy_learning_inbox_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const PAGE=20;
function exact(input,allowed){if(Object.keys(input).some(k=>!allowed.includes(k)))throw Error('invalid_learning_inbox_request');}
function filters(input){
  exact(input,['institutionId','action','status','eventType','cursor']);
  const status=input.status??null,eventType=input.eventType??null;
  if(status!==null&&!['unread','read'].includes(status)||eventType!==null&&!N.TYPES.has(eventType))throw Error('invalid_learning_inbox_filter');
  const cursor=input.cursor??null;
  if(cursor!==null){if(typeof cursor!=='object'||Array.isArray(cursor)||Object.keys(cursor).length!==3||cursor.status!==status||cursor.eventType!==eventType)throw Error('invalid_learning_inbox_cursor');L.identifier(cursor.id);}
  return {status,eventType,cursor};
}
function query(root,uid,status,eventType){let q=root.collection('academy_learning_notifications').where('recipientUid','==',uid);if(status)q=q.where('status','==',status);if(eventType)q=q.where('eventType','==',eventType);return q;}
async function page({db,root,uid,input,verifiedRow}){const {status,eventType,cursor}=filters(input);return db.runTransaction(async tx=>{let q=query(root,uid,status,eventType).orderBy('__name__');if(cursor)q=q.startAfter(cursor.id);const snap=await tx.get(q.limit(PAGE+1)),docs=snap.docs.slice(0,PAGE),items=[];for(const doc of docs)items.push(N.publicRow(await verifiedRow(tx,root,doc.id,uid)));return {scope:N.SCOPE,items,pageSize:PAGE,nextCursor:snap.size>PAGE?{id:docs.at(-1).id,status,eventType}:null};});}
async function counts({root,uid,input}){exact(input,['institutionId','action']);const [total,unread,read]=await txAll([null,'unread','read'].map(status=>query(root,uid,status,null).count().get().then(s=>s.data().count)));if(![total,unread,read].every(x=>Number.isSafeInteger(x)&&x>=0))throw Error('learning_notification_count_failed');return {scope:N.SCOPE,total,unread,read,consistent:total===unread+read};}
module.exports={PAGE,exact,filters,query,page,counts};
