'use strict';
// Aggregate-only queries. Never read or return student records or secret grants.
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const exact=(v,keys)=>v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
const integer=n=>Number.isSafeInteger(n)&&n>=0;
function request(auth,input,now){assertRoot(auth);return parseRange(input,now);}
function parseRange(input,now){if(!exact(input,['institutionId','days'])||![7,30,90].includes(input.days)||!integer(now)||now<90*86400000)throw Error('invalid_enterprise_report_request');const institutionId=L.identifier(input.institutionId,L.INST);if(/^__.*__$/.test(institutionId))throw Error('invalid_enterprise_report_request');return {institutionId,days:input.days,fromMs:now-input.days*86400000,toMs:now};}
async function count(q){const s=await q.count().get(),n=s.data().count;if(!integer(n))throw Error('invalid_enterprise_report_count');return n;}
async function counts(queries){const out={};await Promise.all(Object.entries(queries).map(async([key,q])=>{out[key]=await count(q);}));return out;}
function statusQueries(col,statuses){return Object.fromEntries(statuses.map(s=>[s,col.where('status','==',s)]));}
function within(col,key,range){return col.where(key,'>=',range.fromMs).where(key,'<=',range.toMs);}
// Multiple independent aggregations are not a point-in-time snapshot. Never clamp
// contradictory totals to zero; mark the partition inconsistent for the reader.
function partition(total,values){const sum=values.reduce((n,v)=>n+v,0);if(!integer(total)||!values.every(integer)||!integer(sum))throw Error('invalid_enterprise_report_count');return {unclassified:sum<=total?total-sum:null,inconsistent:sum>total};}
module.exports={exact,integer,request,parseRange,count,counts,statusQueries,within,partition};
