'use strict';
// Explicit selection of students, one lesson per request. Each student transaction is
// independent; no synthesized client identity is accepted from the callable payload.
const {createHash}=require('node:crypto');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const B=require('./academy_wallet_backfill.cjs');
const LIMIT=8;
const hash=x=>createHash('sha256').update(JSON.stringify(x)).digest('hex');
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const uid=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(x)&&!/^__.*__$/.test(x);
const exact=(x,keys)=>x&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
function parse(input){
 const keys=['institutionId','courseId','cohortId','lessonId','action','students','reason'];
 if(!exact(input,keys)||!['preview','claim'].includes(input.action)||!Array.isArray(input.students)||input.students.length<1||input.students.length>LIMIT||typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500||/[\x00-\x1f\x7f]/.test(input.reason))throw Error('invalid_wallet_batch_backfill_request');
 const scope=B.request({institutionId:input.institutionId,courseId:input.courseId,cohortId:input.cohortId,lessonId:input.lessonId,action:'preview',previewDigest:null});
 const seen=new Set();for(const x of input.students){if(!exact(x,['studentUid','previewDigest'])||!uid(x.studentUid)||seen.has(x.studentUid)||(input.action==='preview'?x.previewDigest!==null:!hex(x.previewDigest)))throw Error('invalid_wallet_batch_backfill_students');seen.add(x.studentUid);}
 return {...scope,action:input.action,reason:input.reason.trim(),students:input.students};
}
const eligible=(u,id,inst)=>u&&u.uid===id&&!u.disabled&&u.emailVerified===true&&u.customClaims?.role==='student'&&u.customClaims?.institutionId===inst;
const bind=(actor,p,id,d)=>hash([actor,p.institutionId,p.courseId,p.cohortId,p.lessonId,id,p.reason,d]);
async function run({db,auth,input,lookupUser,verifyActor,timestamp,now=Date.now(),guard=null}){
 const actor=assertRoot(auth),p=parse(input),items=[];
 for(const target of p.students){
  // Revalidate the actual caller before each student's independent transaction.
  await verifyActor(auth);
  try{
   const u=await lookupUser(target.studentUid);
   if(!eligible(u,target.studentUid,p.institutionId)){items.push({studentUid:target.studentUid,status:'ineligible'});continue;}
   const args={db,auth:{uid:u.uid,token:{institutionId:u.customClaims.institutionId,role:'student',email_verified:true}},input:{institutionId:p.institutionId,courseId:p.courseId,cohortId:p.cohortId,lessonId:p.lessonId,action:'preview',previewDigest:null},now,timestamp,administrator:{auth,reason:p.reason}};
   const preview=await B.run(args),digest=bind(actor,p,u.uid,preview.previewDigest);
   if(p.action==='preview'){items.push({studentUid:u.uid,status:'preview',...preview,previewDigest:digest});continue;}
   if(digest!==target.previewDigest){items.push({studentUid:u.uid,status:'conflict'});continue;}
   if(!preview.canClaim){items.push({studentUid:u.uid,status:'capacity'});continue;}
   await verifyActor(auth);
   if(!eligible(await lookupUser(u.uid),u.uid,p.institutionId)){items.push({studentUid:u.uid,status:'ineligible'});continue;}
   const r=await B.run({...args,guard,input:{...args.input,action:'claim',previewDigest:preview.previewDigest}});
   items.push({studentUid:u.uid,status:r.claimed?'claimed':'unchanged',claimed:r.claimed,points:r.claimed? r.points:0});
  }catch(e){items.push({studentUid:target.studentUid,status:e?.message==='invalid_wallet_backfill_conflict'?'conflict':String(e?.message).startsWith('invalid_wallet_extended_audit_')?'audit_required':'failed'});}
 }
 return {scope:'institution_selected_students_lesson_backfill',action:p.action,items,claimed:items.reduce((n,x)=>n+(x.claimed??0),0),points:items.reduce((n,x)=>n+(x.status==='claimed'||x.status==='preview'?x.points:0),0),partial:items.some(x=>!['claimed','unchanged','preview'].includes(x.status))};
}
module.exports={LIMIT,parse,run};
