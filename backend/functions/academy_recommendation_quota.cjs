'use strict';
const {createHash}=require('node:crypto');
const {exact,integer}=require('./academy_enterprise_report_query.cjs');
const key=uid=>createHash('sha256').update(JSON.stringify(uid)).digest('hex');
const ref=(root,uid)=>root.collection('academy_recommendation_quota').doc(key(uid));
const day=now=>Math.floor(now/86400000);
function decode(s,inst,uid,now){const d=day(now);if(!s.exists)return {institutionId:inst,studentUid:uid,day:d,used:0};const r=s.data();if(!exact(r,['institutionId','studentUid','day','used'])||r.institutionId!==inst||r.studentUid!==uid||!integer(r.day)||r.day>d||!integer(r.used)||r.used>10)throw Error('invalid_recommendation_quota');return r.day===d?r:{institutionId:inst,studentUid:uid,day:d,used:0};}
async function reserve(tx,root,uid,now,policy){const r=ref(root,uid),old=decode(await tx.get(r),root.id,uid,now);if(old.used>=policy.dailyStarts)throw Error('recommendation_daily_limit');return {ref:r,row:{...old,used:old.used+1}};}
async function status(db,inst,uid,now,policy){const r=decode(await ref(db.collection('institutions').doc(inst),uid).get(),inst,uid,now);return {used:r.used,limit:policy.dailyStarts,remaining:Math.max(0,policy.dailyStarts-r.used),resetsAtMs:(r.day+1)*86400000};}
module.exports={key,ref,day,decode,reserve,status};
