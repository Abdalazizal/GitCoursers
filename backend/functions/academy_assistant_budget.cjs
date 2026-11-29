'use strict';
const {createHash}=require('node:crypto');
const P=require('./academy_assistant_policy.cjs');
const MAX=10000;
function dayOf(date){if(!(date instanceof Date)||!Number.isFinite(date.getTime()))throw Error('invalid_server_clock');return date.toISOString().slice(0,10);}
function refs(root,uid,day,local=false){const id='ai_'+createHash('sha256').update([uid,day].join('|')).digest('hex').slice(0,48);return {user:root.collection(local?'academy_assistant_local_quotas':'academy_learning_hall_ai_quotas').doc(id),institution:root.collection('academy_assistant_daily_usage').doc(day)};}
function userCount(s,uid,day,local){if(!s.exists)return 0;const r=s.data();if(r.ownerUid!==uid||r.day!==day||!Number.isSafeInteger(r.count)||r.count<1||r.count>(local?100:30))throw Error('assistant_quota_integrity_failed');return r.count;}
function usage(s,day){if(!s.exists)return {day,external:0,local:0};const r=s.data();if(r.day!==day||!['external','local'].every(k=>Number.isSafeInteger(r[k])&&r[k]>=0&&r[k]<=MAX))throw Error('assistant_usage_integrity_failed');return {day,external:r.external,local:r.local};}
async function prepare(tx,root,uid,date,local=false){const policy=await P.readPolicy(tx,root);if(!(local?policy.localEnabled:policy.externalEnabled))throw Error('assistant_disabled_by_policy');const day=dayOf(date),r=refs(root,uid,day,local),u=userCount(await tx.get(r.user),uid,day,local),total=usage(await tx.get(r.institution),day),limit=local?policy.localDailyLimit:policy.dailyLimit,key=local?'local':'external';if(u>=limit)throw Error('assistant_daily_limit');if(total[key]>=(local?MAX:policy.institutionDailyLimit))throw Error('assistant_institution_daily_limit');return {policy,quota:{used:u+1,limit,dayUtc:day},write:()=>{tx.set(r.user,{ownerUid:uid,day,count:u+1});tx.set(r.institution,{...total,[key]:total[key]+1});}};}
module.exports={dayOf,refs,userCount,usage,prepare};
