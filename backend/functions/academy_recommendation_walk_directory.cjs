'use strict';
const D=require('./academy_discovery_contract.cjs'),T=require('./academy_recommendation_walk_tree.cjs');
const {integer}=require('./academy_enterprise_report_query.cjs');
const directory=require('./academy_discovery_service.cjs').run;
const CURSOR={cohorts:'cohortCursor',programs:'programCursor',courses:'courseCursor'},DONE={cohorts:'cohortDone',programs:'programDone',courses:'courseDone'};
function input(inst,stage,t){return {institutionId:inst,action:stage,cursor:t[CURSOR[stage]],...(stage==='cohorts'?{}:t.cohort),...(stage==='courses'?{programId:t.program}:{})};}
function consume(t,stage,r,inst){const current=t[CURSOR[stage]];if(r?.scope!=='own_verified_learning_directory'||r.institutionId!==inst||r.action!==stage||!Array.isArray(r.items)||r.items.length>D.PAGE||!integer(r.scanned)||r.scanned<r.items.length||r.scanned>D.PAGE+1||!(r.nextCursor===null||typeof r.nextCursor==='string'&&r.nextCursor>(current??'')))throw Error('invalid_walk_directory_page');if(r.nextCursor!==null)D.id(r.nextCursor);let rows;if(stage==='cohorts')rows=T.queue(r.items.map(x=>({departmentId:x.departmentId,cohortId:x.cohortId})),T.cohort,x=>`${x.departmentId}/${x.cohortId}`);else if(stage==='programs')rows=T.queue(r.items.map(x=>x.programId),v=>D.id(v),v=>v);else rows=T.queue(r.items.map(x=>{if(x.cohortId!==t.cohort.cohortId)throw Error('invalid_walk_course_scope');return x.courseId;}),v=>D.id(v),v=>v);t[stage]=rows;t[CURSOR[stage]]=r.nextCursor;t[DONE[stage]]=r.nextCursor===null;return rows.length;}
async function read({db,auth,inst,stage,tree,verifyActor,discover=directory}){const result=await discover({db,auth,input:input(inst,stage,tree),verifyActor});return consume(tree,stage,result,inst);}
module.exports={input,consume,read};
