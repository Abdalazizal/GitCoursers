'use strict';
function content(data){if(typeof data?.title!=='string'||!data.title.trim()||data.title.length>180||typeof data.markdown!=='string'||Buffer.byteLength(data.markdown)>300000)throw Error('invalid');return {title:data.title.trim(),markdown:data.markdown};}
const {identifier}=require('./knowledge_safe_identifiers.cjs');
const W=require('./knowledge_share_access_window.cjs');
function access(row,uid,write=false,now=Date.now()){if(!row||row.revoked||!(row.owner===uid||row.recipient===uid&&(!write||W.recipientCanEdit(row,now))))throw Error('denied');}
function create(data,uid,now=Date.now()){const recipient=identifier(data.recipient);if(recipient===uid||!['read','edit'].includes(data.role))throw Error('invalid');return W.applyWindow({...content(data),owner:uid,recipient,role:data.role,revision:1,revoked:false,lastEditor:uid},data,now);}
function nextRevision(row){if(!Number.isSafeInteger(row?.revision)||row.revision<1||row.revision>=Number.MAX_SAFE_INTEGER-1)throw Error('invalid');return row.revision+1;}
function edit(row,data,uid){access(row,uid,true);if(data.expectedRevision!==row.revision)throw Error('conflict');return {...row,...content(data),revision:nextRevision(row),lastEditor:uid};}
function revoke(row,uid,expectedRevision){if(!row||row.owner!==uid)throw Error('denied');if(row.revoked)return row;if(expectedRevision!==undefined&&expectedRevision!==row.revision)throw Error('conflict');return {...row,revoked:true,revision:nextRevision(row)};}
module.exports={identifier,access,create,edit,revoke};
function changeRole(row,data,uid,now=Date.now()){access(row,uid);if(row.owner!==uid)throw Error('denied');if(!['read','edit'].includes(data.role))throw Error('invalid');if(data.expectedRevision!==row.revision)throw Error('conflict');return W.applyWindow({...row,role:data.role,revision:nextRevision(row)},data,now);}
function mergeEdit(row,data,uid,base){access(row,uid,true);if(!base||base.revision!==data.expectedRevision||base.revision>=row.revision)throw Error('conflict');const proposed=content(data),merged={};for(const k of ['title','markdown']){if(proposed[k]===base[k])merged[k]=row[k];else if(row[k]===base[k]||row[k]===proposed[k])merged[k]=proposed[k];else if(k==='markdown')merged[k]=mergeLines(base[k],proposed[k],row[k]);else throw Error('conflict');}return edit(row,{...merged,expectedRevision:row.revision},uid);}
module.exports.changeRole=changeRole;module.exports.mergeEdit=mergeEdit;
// Bounded LCS diff, with conservative fallback for large documents.
const {lineChanges}=require('./knowledge_share_resolution/line_changes.cjs');
function mergeLines(base,local,remote){
 if(local===remote||remote===base)return local;if(local===base)return remote;
 const b=base.split('\n'),x=lineChanges(b,local.split('\n')),y=lineChanges(b,remote.split('\n'));
 const all=[...x];
 for(const c of y){let duplicate=false;for(const h of x){
  if(h.start===c.start&&h.end===c.end&&JSON.stringify(h.lines)===JSON.stringify(c.lines)){duplicate=true;continue;}
  if(h.start===c.start&&h.end===c.end&&h.end===h.start+1&&h.lines.length===1&&c.lines.length===1){h.lines=[require('./knowledge_grapheme_merge.cjs').merge(b[h.start],h.lines[0],c.lines[0])];duplicate=true;continue;}
  if(h.start===c.start||!(h.end<=c.start||c.end<=h.start))throw Error('conflict');
 }if(!duplicate)all.push(c);}
 const result=[];let cursor=0;
 for(const c of all.sort((a,b)=>a.start-b.start)){for(let i=cursor;i<c.start;i++)result.push(b[i]);for(const line of c.lines)result.push(line);cursor=c.end;}
 for(let i=cursor;i<b.length;i++)result.push(b[i]);
 return result.join('\n');
}
function comment(row,uid,data){access(row,uid);if(typeof data.text!=='string'||!data.text.trim()||Buffer.byteLength(data.text)>8000)throw Error('invalid');return {author:uid,text:data.text.trim(),revision:row.revision};}
module.exports.mergeLines=mergeLines;module.exports.comment=comment;
function commentPage(data){const limit=data.limit??25;if(!Number.isInteger(limit)||limit<1||limit>50)throw Error('invalid');return {limit,after:data.after==null?null:identifier(data.after)};}
function canDeleteComment(row,uid,comment){access(row,uid);if(!comment||!(row.owner===uid||comment.author===uid))throw Error('denied');}
module.exports.commentPage=commentPage;module.exports.canDeleteComment=canDeleteComment;
function restoreRevision(row,base,data,uid){access(row,uid,true);if(row.owner!==uid)throw Error('denied');if(data.expectedRevision!==row.revision)throw Error('conflict');if(!base||base.revision!==data.revision||base.revision>=row.revision)throw Error('invalid');return edit(row,{...content(base),expectedRevision:row.revision},uid);}
function historyRevision(data){if(!Number.isSafeInteger(data.revision)||data.revision<1)throw Error('invalid');return data.revision;}
module.exports.restoreRevision=restoreRevision;module.exports.historyRevision=historyRevision;
