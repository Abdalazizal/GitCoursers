'use strict';
// Fixed bounded receipt journal: the latest receipt holds the ordered IDs of
// up to 50 previous receipts. No request text or approval token is archived.
const C=require('./contract.cjs');
const MAX_HISTORY=50;
const validId=v=>typeof v==='string'&&/^[a-f0-9]{32}$/.test(v);
function ids(row){
 if(!row)return [];
 const list=row.historyIds??[];
 if(!Array.isArray(list)||list.length>MAX_HISTORY||list.length>=row.sequence||new Set(list).size!==list.length||list.some(v=>!validId(v)||v===row.operationId))throw Error('invalid');
 return list;
}
function collection(target){return target.collection('history');}
function assertUnused(previous,id){if(ids(previous).includes(id))throw Error('conflict');}
function archive(tx,target,previous,next){
 assertUnused(previous,next.operationId);
 if(!previous)return {...next,historyIds:[]};
 const history=collection(target),old=[...ids(previous),previous.operationId];
 const {historyIds,...record}=previous;
 tx.create(history.doc(previous.operationId),record);
 if(old.length>MAX_HISTORY)tx.delete(history.doc(old.shift()));
 return {...next,historyIds:old};
}
async function find({tx,target,latest,uid,operationId}){
 if(!validId(operationId))throw Error('invalid');
 if(latest?.operationId===operationId)return latest;
 const list=ids(latest),index=list.indexOf(operationId);
 if(index<0)return null;
 const row=C.stored((await tx.get(collection(target).doc(operationId))).data(),uid);
 if(!row||row.operationId!==operationId||row.sequence!==latest.sequence-list.length+index||Object.hasOwn(row,'historyIds'))throw Error('invalid');
 return row;
}
async function page({tx,target,latest,uid,before=null,limit=10}){
 if(before!==null&&(!Number.isSafeInteger(before)||before<1)||!Number.isInteger(limit)||limit<1||limit>10)throw Error('invalid');
 const ordered=latest?[...ids(latest),latest.operationId].reverse():[];
 const selected=ordered.filter((_,i)=>before===null||latest.sequence-i<before).slice(0,limit+1);
 const items=[];
 for(const id of selected.slice(0,limit))items.push(C.publicReceipt(await find({tx,target,latest,uid,operationId:id})));
 return {items,nextCursor:selected.length>limit?items.at(-1).sequence:null,retained:ordered.length};
}
module.exports={ids,assertUnused,archive,find,page,MAX_HISTORY};
