'use strict';
const S=require('./academy_foundation_security_logic.cjs');
const KINDS=new Set(['access','correction','deletion','restriction']);
const STATES=new Set(['submitted','in_review','resolved','rejected']);
function request(data,auth){
 const uid=S.assertSignedIn(auth);
 if(!data||typeof data!=='object'||Array.isArray(data)||!KINDS.has(data.kind))throw Error('invalid_privacy_kind');
 const note=data.note??'';
 if(typeof note!=='string'||note.length>1000||/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/.test(note))throw Error('invalid_privacy_note');
 if(Object.keys(data).some(k=>!['kind','note'].includes(k)))throw Error('invalid_privacy_payload');
 return {uid,kind:data.kind,note:note.trim()};
}
function page(data){
 if(!data||typeof data!=='object'||Array.isArray(data))throw Error('invalid_privacy_page');
 if(Object.keys(data).some(k=>!['limit','cursor'].includes(k)))throw Error('invalid_privacy_page');
 const limit=data.limit===undefined?20:data.limit;
 if(!Number.isInteger(limit)||limit<1||limit>50)throw Error('invalid_privacy_limit');
 if(data.cursor!==undefined&&(typeof data.cursor!=='string'||!/^[A-Za-z0-9]{1,100}$/.test(data.cursor)))throw Error('invalid_privacy_cursor');
 return {limit,cursor:data.cursor||null};
}
function decision(data,auth){
 S.assertSignedIn(auth);
 if(!data||typeof data!=='object'||Array.isArray(data)||typeof data.id!=='string'||!/^[A-Za-z0-9]{1,100}$/.test(data.id))throw Error('invalid_privacy_decision');
 if(!['in_review','resolved','rejected'].includes(data.status))throw Error('invalid_privacy_status');
 if(typeof data.reason!=='string'||data.reason.trim().length<5||data.reason.length>1000)throw Error('invalid_privacy_reason');
 if(Object.keys(data).some(k=>!['id','status','reason'].includes(k)))throw Error('invalid_privacy_decision');
 return {id:data.id,status:data.status,reason:data.reason.trim()};
}
function canTransition(from,to){return (from==='submitted'&&['in_review','rejected'].includes(to))||(from==='in_review'&&['resolved','rejected'].includes(to));}
function sanitize(id,doc){return {id,kind:doc.kind,status:STATES.has(doc.status)?doc.status:'submitted',note:doc.note||'',createdAtMs:doc.createdAtMs||null,updatedAtMs:doc.updatedAtMs||null,decisionReason:doc.decisionReason||null};}
module.exports={request,page,decision,canTransition,sanitize};
