'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const {exact}=require('./academy_enterprise_report_query.cjs');
const {id}=require('./academy_discovery_contract.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const PAGE=8;
function parse(auth,input){
 assertRoot(auth);
 const fields={courses:[],lessons:['courseId'],cohorts:['courseId'],preview:['courseId','cohortId','lessonId','reason']};
 if(!input||typeof input.action!=='string'||!Object.hasOwn(fields,input.action)||!exact(input,['institutionId','action','cursor',...fields[input.action]]))throw Error('invalid_backfill_directory_request');
 const p={institutionId:id(input.institutionId,L.INST),action:input.action,cursor:input.cursor===null?null:id(input.cursor)};if(p.action!=='courses')p.courseId=id(input.courseId);
 if(p.action==='preview'){
  p.cohortId=id(input.cohortId);p.lessonId=id(input.lessonId);
  if(typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500||/[\x00-\x1f\x7f]/.test(input.reason))throw Error('invalid_backfill_directory_reason');p.reason=input.reason.trim();
 }return p;
}
async function page(tx,query,cursor,project){query=query.orderBy('__name__');if(cursor!==null)query=query.startAfter(cursor);const snap=await tx.get(query.limit(PAGE+1));const rows=snap.docs.slice(0,PAGE);const items=[];for(const d of rows){id(d.id);const value=await project(d);if(value)items.push(value);}return {items,scanned:rows.length,excluded:rows.length-items.length,nextCursor:snap.docs.length>PAGE?rows.at(-1).id:null};}
module.exports={PAGE,parse,page};
