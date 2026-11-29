'use strict';
const D=require('./academy_discovery_contract.cjs');
const {exact}=require('./academy_enterprise_report_query.cjs');
const cursor=v=>v===null?null:D.id(v);
const empty=()=>({cohortCursor:null,cohortDone:false,cohorts:[],cohort:null,programCursor:null,programDone:false,programs:[],program:null,courseCursor:null,courseDone:false,courses:[],course:null,lessonCursor:null});
function cohort(v){if(!exact(v,['departmentId','cohortId']))throw Error('invalid_walk_cohort');return {departmentId:D.id(v.departmentId),cohortId:D.id(v.cohortId)};}
function queue(v,parse,key){if(!Array.isArray(v)||v.length>D.PAGE)throw Error('invalid_walk_queue');const values=v.map(parse);if(new Set(values.map(key)).size!==values.length)throw Error('invalid_walk_queue');return values;}
function validate(t){if(!exact(t,Object.keys(empty()))||!['cohortDone','programDone','courseDone'].every(k=>typeof t[k]==='boolean'))throw Error('invalid_walk_tree');for(const k of ['cohortCursor','programCursor','courseCursor','lessonCursor','program','course'])cursor(t[k]);queue(t.cohorts,cohort,v=>`${v.departmentId}/${v.cohortId}`);queue(t.programs,v=>D.id(v),v=>v);queue(t.courses,v=>D.id(v),v=>v);if(t.cohort!==null)cohort(t.cohort);if((t.cohort===null&&(t.programs.length||t.programCursor!==null||t.programDone||t.program!==null))||(t.program===null&&(t.courses.length||t.courseCursor!==null||t.courseDone||t.course!==null))||(t.course===null&&t.lessonCursor!==null))throw Error('invalid_walk_tree_parent');return t;}
function clearProgram(t){Object.assign(t,{program:null,courseCursor:null,courseDone:false,courses:[],course:null,lessonCursor:null});}
function clearCohort(t){clearProgram(t);Object.assign(t,{cohort:null,programCursor:null,programDone:false,programs:[]});}
// Select next external read, consuming only already validated queue entries. No reads here.
function select(t){for(let i=0;i<12;i++){if(t.course!==null)return 'progress';if(t.program!==null){if(t.courses.length){t.course=t.courses.shift();return 'progress';}if(!t.courseDone)return 'courses';clearProgram(t);continue;}if(t.cohort!==null){if(t.programs.length){t.program=t.programs.shift();continue;}if(!t.programDone)return 'programs';clearCohort(t);continue;}if(t.cohorts.length){t.cohort=t.cohorts.shift();continue;}if(!t.cohortDone)return 'cohorts';return 'complete';}throw Error('invalid_walk_transition');}
module.exports={empty,validate,cohort,queue,select,clearProgram,clearCohort};
