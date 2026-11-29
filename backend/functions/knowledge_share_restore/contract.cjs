'use strict';
const L=require('../knowledge_collaboration_logic.cjs'),R=require('../knowledge_share_revision.cjs'),E=require('../knowledge_share_receipt/approved.cjs');
const {digest}=require('../knowledge_share_receipt/contract.cjs');
function request(data,id,commit){
 const {payload,envelope}=E.split(data);const keys=['id','expectedRevision','revision',...(commit?['approval']:[])];
 if(Object.keys(payload).length!==keys.length||keys.some(k=>!Object.hasOwn(payload,k))||L.identifier(payload.id)!==id||commit&&(!envelope||typeof payload.approval!=='string'||!/^[a-f0-9]{64}$/.test(payload.approval))||!commit&&envelope)throw Error('invalid');
 R.revision(payload.expectedRevision);R.revision(payload.revision);if(payload.revision>=payload.expectedRevision)throw Error('invalid');return {payload,envelope};
}
function owner(row,uid){L.access(row,uid,true);if(row.owner!==uid)throw Error('denied');R.revision(row.revision);}
function prepare({id,uid,current,base,payload}){
 owner(current,uid);const row=L.restoreRevision(current,base,payload,uid),unchanged=row.title===current.title&&row.markdown===current.markdown;
 const result={row:unchanged?current:row,unchanged,merged:false};
 const approval=digest(['restore-v1',id,uid,current.revision,current.title,current.markdown,current.owner,current.recipient,current.role,current.editExpiresAtMs??null,base.revision,base.title,base.markdown,base.lastEditor??null,result.row.revision]);
 return {result,approval};
}
module.exports={request,owner,prepare};
