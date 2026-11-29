'use strict';
/**
 * Private messages inside one institution, between a student and staff
 * (teacher or admin), or between staff. Student-to-student private messages
 * are not offered: learners talk in the moderated lesson discussion.
 * Plain text only, no links; recipients can report a message to the
 * institution's admins. Pure validation and shaping; no I/O here.
 */
const {createHash}=require('node:crypto');
const INST=/^[A-Za-z0-9_-]{1,120}$/;
const UID=/^[A-Za-z0-9_-]{1,128}$/;
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const ROLES=new Set(['student','teacher','admin']);
const MAX_PER_HOUR=30;
const PAGE=50;
const ALLOWED={
  send:['institutionId','action','toEmail','toUid','text'],
  inbox:['institutionId','action'],
  read:['institutionId','action','conversationId','beforeSeq'],
  report:['institutionId','action','conversationId','seq','reason'],
  reports:['institutionId','action'],
  resolveReport:['institutionId','action','reportId','decision','reason'],
};
const BAD_TEXT=/[<>\u0000-\u0008\u000b-\u001f\u007f]/u;
const LINK=/\b(?:https?:\/\/|www\.|data:|javascript:)/iu;

function request(value){
  if(!value||typeof value!=='object'||Array.isArray(value)||JSON.stringify(value).length>4200||
    typeof value.action!=='string'||!Object.hasOwn(ALLOWED,value.action)||
    Object.keys(value).some(k=>!ALLOWED[value.action].includes(k)))
    throw Error('invalid_message_request');
  if(typeof value.institutionId!=='string'||!INST.test(value.institutionId))throw Error('invalid_message_scope');
  switch(value.action){
    case 'send':{
      const byUid=typeof value.toUid==='string',byEmail=typeof value.toEmail==='string';
      if(byUid===byEmail)throw Error('invalid_message_recipient');
      if(byUid&&!UID.test(value.toUid))throw Error('invalid_message_recipient');
      if(byEmail&&(value.toEmail.length>254||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.toEmail)))
        throw Error('invalid_message_recipient');
      text(value.text);break;
    }
    case 'read':
      conversation(value.conversationId);
      if(value.beforeSeq!==undefined&&(!Number.isSafeInteger(value.beforeSeq)||value.beforeSeq<1))
        throw Error('invalid_message_cursor');
      break;
    case 'report':
      conversation(value.conversationId);
      if(!Number.isSafeInteger(value.seq)||value.seq<1)throw Error('invalid_message_seq');
      reason(value.reason);break;
    case 'resolveReport':
      if(typeof value.reportId!=='string'||!ID.test(value.reportId))throw Error('invalid_message_report');
      if(!['dismiss','confirm'].includes(value.decision))throw Error('invalid_message_decision');
      reason(value.reason);break;
  }
  return value;
}
function text(value){
  if(typeof value!=='string'||value.trim().length<1||value.length>2000||BAD_TEXT.test(value)||LINK.test(value))
    throw Error('invalid_message_text');
  return value.trim();
}
function reason(value){
  if(typeof value!=='string'||value.trim().length<8||value.length>300||BAD_TEXT.test(value)||LINK.test(value))
    throw Error('invalid_message_reason');
  return value.trim();
}
function conversation(value){
  if(typeof value!=='string'||!/^pm_[a-f0-9]{48}$/.test(value))throw Error('invalid_message_conversation');
  return value;
}
/** Same id for both directions of a pair inside one institution. */
function conversationId(inst,a,b){
  if(!INST.test(inst)||!UID.test(a)||!UID.test(b)||a===b)throw Error('invalid_message_pair');
  const [x,y]=[a,b].sort();
  return 'pm_'+createHash('sha256').update([inst,x,y].join('\u0000')).digest('hex').slice(0,48);
}
/**
 * Who may write to whom. Both must be verified, enabled members of the same
 * institution; at least one side is staff.
 */
function assertPair({inst,sender,recipient}){
  if(!sender||!recipient||sender.uid===recipient.uid)throw Error('invalid_message_pair');
  for(const p of [sender,recipient]){
    if(!p.emailVerified||p.disabled||p.institutionId!==inst||!ROLES.has(p.role))
      throw Error('message_recipient_unavailable');
  }
  if(sender.role==='student'&&recipient.role==='student')throw Error('message_students_not_allowed');
  return true;
}
/** Hour bucket for the per-sender rate limit. */
function hourKey(nowMs){
  if(!Number.isSafeInteger(nowMs)||nowMs<0)throw Error('invalid_message_time');
  return new Date(nowMs).toISOString().slice(0,13);
}
function nextCount(row,key){
  const count=row&&row.hour===key&&Number.isSafeInteger(row.count)?row.count:0;
  if(count>=MAX_PER_HOUR)throw Error('message_rate_limited');
  return {hour:key,count:count+1};
}
/** Inbox row for one participant after a message. */
function inboxRow({conversationId:id,other,otherLabel,text:t,fromSelf,nowMs,previous}){
  const unread=fromSelf?0:((previous&&Number.isSafeInteger(previous.unread)?previous.unread:0)+1);
  return {conversationId:id,otherUid:other,otherLabel:String(otherLabel||'').slice(0,120),
    lastText:t.length>120?t.slice(0,117)+'…':t,lastFromSelf:fromSelf,lastAtMs:nowMs,unread};
}
module.exports={request,text,reason,conversationId,assertPair,hourKey,nextCount,inboxRow,
  MAX_PER_HOUR,PAGE};
