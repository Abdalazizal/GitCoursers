'use strict';
const C=require('./academy_backfill_plan_contract.cjs');
const Directory=require('./academy_backfill_directory_service.cjs');
function common(row){return {institutionId:row.institutionId,courseId:row.courseId};}
async function preview(args,row){if(row.status!=='ready')throw Error('backfill_plan_not_ready');
 if(!row.lessonId){const p=await Directory.run({...args,input:{...common(row),action:'lessons',cursor:row.lessonCursor}});const counts={...row.counts,directoryPages:row.counts.directoryPages+1,catalogExcluded:row.counts.catalogExcluded+p.excluded};row={...row,counts};if(counts.directoryPages>=C.MAX_PAGES)return {...row,status:'capped'};if(!p.items.length){return {...row,lessonCursor:p.nextCursor??row.lessonCursor,status:p.nextCursor?'ready':'complete'};}const lessonId=p.items[0].lessonId;row={...row,lessonId,rosterCursor:null};}
 const page=await Directory.run({...args,now:args.clock(),input:{...common(row),action:'preview',cohortId:row.cohortId,lessonId:row.lessonId,cursor:row.rosterCursor,reason:row.reason}});
 const pending=makePending(page);
 return {...row,status:'pending',pending};
}
function makePending(page){const eligible=page.items.filter(x=>x.status==='preview'&&x.canClaim&&x.eligible>0);const blocked=page.items.filter(x=>x.status!=='preview'||!x.canClaim&&x.eligible>0).length;return {nextCursor:page.nextCursor,scanned:page.scanned,excluded:page.excluded,blocked,partial:page.partial||blocked>0,students:eligible.map(x=>({studentUid:x.studentUid,previewDigest:x.previewDigest})),points:eligible.reduce((a,x)=>a+x.points,0),eligible:eligible.reduce((a,x)=>a+x.eligible,0)};}
function advance(row,result,skip){const p=row.pending,counts={...row.counts,pages:row.counts.pages+1,scanned:row.counts.scanned+p.scanned,excluded:row.counts.excluded+p.excluded,blocked:row.counts.blocked+p.blocked,claimed:row.counts.claimed+(result?.claimed??0),points:row.counts.points+(result?.points??0),skipped:row.counts.skipped+(skip?1:0),partial:row.counts.partial+(p.partial||result?.partial?1:0)};return {...row,counts,status:counts.pages>=C.MAX_PAGES?'capped':'ready',lessonId:p.nextCursor?row.lessonId:null,lessonCursor:p.nextCursor?row.lessonCursor:row.lessonId,rosterCursor:p.nextCursor,pending:null,leaseUntilMs:null};}
module.exports={preview,advance,makePending};
