'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const {exact}=require('./academy_enterprise_report_query.cjs');
const PAGE=10;
function id(v,p){const s=L.identifier(v,p);if(/^__.*__$/.test(s))throw Error('invalid_discovery_id');return s;}
function request(auth,input){if(!input||!['cohorts','programs','courses'].includes(input.action))throw Error('invalid_discovery_request');const keys=['institutionId','action','cursor',...(input.action==='cohorts'?[]:['cohortId','departmentId']),...(input.action==='courses'?['programId']:[])];if(!exact(input,keys))throw Error('invalid_discovery_request');const institutionId=id(input.institutionId,L.INST);L.member(auth,institutionId,['student']);const p={institutionId,action:input.action,cursor:input.cursor===null?null:id(input.cursor)};for(const k of keys.filter(k=>['cohortId','departmentId','programId'].includes(k)))p[k]=id(input[k]);return p;}
function title(v){if(typeof v!=='string'||!v.trim()||v.length>200)throw Error('invalid_discovery_title');return v;}
async function page(tx,q,cursor,project){q=q.orderBy('__name__');if(cursor)q=q.startAfter(cursor);const s=await tx.get(q.limit(PAGE+1));if(s.docs.length>PAGE+1)throw Error('invalid_discovery_page');const docs=s.docs.slice(0,PAGE),items=[];for(const d of docs){id(d.id);const item=await project(d);if(item)items.push(item);}return {items,scanned:docs.length,nextCursor:s.docs.length>PAGE?docs.at(-1).id:null};}
module.exports={PAGE,id,request,title,page};
