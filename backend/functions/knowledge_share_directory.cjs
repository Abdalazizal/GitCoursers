'use strict';
const {identifier}=require('./knowledge_safe_identifiers.cjs');
const W=require('./knowledge_share_access_window.cjs');
function request(input){if(!input||Array.isArray(input)||Object.keys(input).some(k=>!['direction','limit','cursor'].includes(k))||!['owner','recipient'].includes(input.direction))throw Error('invalid');const limit=input.limit??25;if(!Number.isInteger(limit)||limit<1||limit>50)throw Error('invalid');return {direction:input.direction,limit,cursor:input.cursor==null?null:identifier(input.cursor)};}
function item(doc,uid,direction,now){const r=doc.data();if(r[direction]!==uid)throw Error('denied');if(r.revoked&&direction==='recipient')return null;return {id:doc.id,title:r.revoked?'':r.title,owner:r.owner,recipient:r.recipient,role:r.role,canEdit:!r.revoked&&(r.owner===uid||W.recipientCanEdit(r,now)),editExpiresAtMs:r.editExpiresAtMs??null,revision:r.revision,revoked:r.revoked===true};}
async function page({db,uid,input,now=Date.now()}){const p=request(input);let q=db.collection('knowledge_collaboration').where(p.direction,'==',uid).orderBy('__name__');if(p.cursor)q=q.startAfter(p.cursor);const result=await q.limit(p.limit+1).get(),docs=result.docs.slice(0,p.limit);return {items:docs.map(d=>item(d,uid,p.direction,now)).filter(Boolean),nextCursor:result.docs.length>p.limit?docs.at(-1).id:null,scanned:docs.length};}
module.exports={request,item,page};
