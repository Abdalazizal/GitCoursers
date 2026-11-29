'use strict';
/** Privacy-preserving operational counters, NOT grades, attendance or mastery. */
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const STATUS=['pending','published','rejected','hidden','deleted'];
function request(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>500||Object.keys(input).some(k=>!['institutionId','action'].includes(k))||
    input.action!=='summary'||typeof input.institutionId!=='string'||!ID.test(input.institutionId))
    throw Error('invalid_insights_request');
  return input;
}
function result(counts,generatedAt){
  if(!counts||typeof counts!=='object'||!STATUS.every(k=>Number.isSafeInteger(counts[k])&&counts[k]>=0)||
    !Number.isSafeInteger(counts.sessions)||counts.sessions<0||
    !Number.isSafeInteger(counts.reports)||counts.reports<0)
    throw Error('invalid_insights_counts');
  return {scope:'operational_non_official',discussion:{...Object.fromEntries(STATUS.map(k=>[k,counts[k]]))},
    scheduledSessionRecords:counts.sessions,reportedItems:counts.reports,
    generatedAt,limitations:'Counts are institutional operational records; no verified attendance, grades or completion.'};
}
module.exports={STATUS,request,result};
