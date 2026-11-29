'use strict';
const C=require('./academy_backfill_directory_contract.cjs');
const S=require('./academy_backfill_directory_store.cjs');
const B=require('./academy_wallet_batch_backfill.cjs');
async function run(args){const {db,auth,input,verifyActor}=args,p=C.parse(auth,input);await verifyActor(auth);const page=await S.scan(db,p);await verifyActor(auth);if(p.action!=='preview')return {scope:'institution_backfill_directory',action:p.action,...page};
 const result=page.items.length?await B.run({...args,input:{institutionId:p.institutionId,courseId:p.courseId,cohortId:p.cohortId,lessonId:p.lessonId,action:'preview',reason:p.reason,students:page.items}}):{scope:'institution_selected_students_lesson_backfill',action:'preview',items:[],claimed:0,points:0,partial:false};
 await verifyActor(auth);return {...result,scanned:page.scanned,excluded:page.excluded,nextCursor:page.nextCursor,partial:result.partial||page.excluded>0};}
module.exports={run};
