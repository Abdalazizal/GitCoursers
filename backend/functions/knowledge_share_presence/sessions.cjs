'use strict';
const L=require('../knowledge_collaboration_logic.cjs');
const TTL=45000,MAX_SESSIONS=8,MODES=['viewing','editing'];
const validId=v=>typeof v==='string'&&/^[a-f0-9]{32}$/.test(v);
const validTime=v=>Number.isSafeInteger(v)&&v>=0&&v<=Number.MAX_SAFE_INTEGER-TTL;
function active(row,raw,role,now){
 if(!validTime(now))throw Error('invalid');
 if(!raw||raw.uid!==row[role]||raw.role!==role)return [];
 const valid=s=>s&&MODES.includes(s.mode)&&validTime(s.seenAtMs)&&s.seenAtMs<=now&&now-s.seenAtMs<TTL;
 if(raw.schema===1)return valid(raw)?[{id:'legacy',mode:raw.mode,seenAtMs:raw.seenAtMs}]:[];
 if(raw.schema!==2||!Array.isArray(raw.sessions)||raw.sessions.length>MAX_SESSIONS||new Set(raw.sessions.map(s=>s?.id)).size!==raw.sessions.length)return [];
 if(raw.sessions.some(s=>!s||Object.keys(s).length!==3||!(s.id==='legacy'||validId(s.id))||!MODES.includes(s.mode)||!validTime(s.seenAtMs)))return [];
 return raw.sessions.filter(valid);
}
function next(row,uid,role,raw,id,mode,now){
 L.access(row,uid,mode==='editing',now);const sessions=active(row,raw,role,now).filter(s=>s.id!==id);
 if(mode!=='leave'){
  if(sessions.length>=MAX_SESSIONS)throw Error('conflict');
  sessions.push({id,mode,seenAtMs:now});
 }
 return {schema:2,uid,role,sessions};
}
function peer(row,raw,role,now,{includeCount=false}={}){
 const sessions=active(row,raw,role,now);
 if(!sessions.length)return {role,active:false};
 let editing=sessions.some(s=>s.mode==='editing');if(editing){try{L.access(row,row[role],true,now);}catch{editing=false;}}
 // Expire the aggregate at the earliest expiry, so its count/mode is never
 // displayed after any contributing session has expired without a new pulse.
 const remainingMs=Math.min(...sessions.map(s=>TTL-(now-s.seenAtMs)));
 return {role,active:true,mode:editing?'editing':'viewing',remainingMs,...(includeCount?{sessionCount:sessions.length}:{})};
}
function input(data,ref){if(!data||typeof data!=='object'||Array.isArray(data)||Object.keys(data).length!==3||L.identifier(data.id)!==ref.id||!validId(data.sessionId)||![...MODES,'leave'].includes(data.mode))throw Error('invalid');return {id:data.sessionId,mode:data.mode};}
module.exports={active,next,peer,input,MAX_SESSIONS};
