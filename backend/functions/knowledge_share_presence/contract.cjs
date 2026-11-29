'use strict';
const L=require('../knowledge_collaboration_logic.cjs');
const TTL_MS=45000,MODES=['viewing','editing'];
function time(value){if(!Number.isSafeInteger(value)||value<0||value>Number.MAX_SAFE_INTEGER-TTL_MS)throw Error('invalid');return value;}
function input(data,ref){if(!data||typeof data!=='object'||Array.isArray(data)||Object.keys(data).length!==2||L.identifier(data.id)!==ref.id||!MODES.includes(data.mode))throw Error('invalid');return data.mode;}
function actor(row,uid){L.access(row,uid);return row.owner===uid?'owner':'recipient';}
function record(row,uid,mode,now){const role=actor(row,uid);if(mode==='editing')L.access(row,uid,true,now);return {schema:1,uid,role,mode,seenAtMs:time(now)};}
function peer(row,raw,uid,now){const role=actor(row,uid)==='owner'?'recipient':'owner',expected=row[role];time(now);
 if(raw===undefined)return {role,active:false};
 if(raw?.schema===2)return require('./sessions.cjs').peer(row,raw,role,now);
 if(!raw||raw.schema!==1||raw.uid!==expected||raw.role!==role||!MODES.includes(raw.mode)||!Number.isSafeInteger(raw.seenAtMs)||raw.seenAtMs<0||raw.seenAtMs>now||now-raw.seenAtMs>=TTL_MS)return {role,active:false};
 let mode=raw.mode;if(mode==='editing'){try{L.access(row,expected,true,now);}catch{mode='viewing';}}
 return {role,active:true,mode,remainingMs:TTL_MS-(now-raw.seenAtMs)};
}
module.exports={TTL_MS,input,actor,record,peer};
