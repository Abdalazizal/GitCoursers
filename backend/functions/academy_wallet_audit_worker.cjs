'use strict';
// Bounded, resumable scheduler; no balance mutation is authorized by this worker.
const J=require('./academy_wallet_audit_jobs.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const LIMIT=8;
const hex=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
function pathParts(path){
 const p=typeof path==='string'?path.split('/'):[];
 if(p.length!==4||p[0]!=='institutions'||p[2]!=='academy_wallet_audit_jobs'||!hex(p[3]))throw Error('invalid_wallet_job_path');
 L.identifier(p[1],L.INST);return {institutionId:p[1],jobKey:p[3]};
}
async function processCandidate({db,doc,lookupUser,now,timestamp}){
 const {institutionId}=pathParts(doc.ref.path),row=doc.data(),studentUid=row?.studentUid;
 if(J.refFor(db.collection('institutions').doc(institutionId),studentUid).path!==doc.ref.path)throw Error('invalid_wallet_job_path');
 const j=J.checked(doc,institutionId,studentUid);
 if(j.status!=='running'||j.automatic!==true)return 'skipped';
 const authorizer=typeof j.automationBy==='string'?await lookupUser(j.automationBy):null;
 const student=await lookupUser(studentUid);
 const issue=!authorizer||authorizer.uid!==j.automationBy||authorizer.disabled||authorizer.emailVerified!==true||authorizer.customClaims?.platformRoot!==true?'authorizer_ineligible':!student||student.uid!==studentUid||student.disabled||student.emailVerified!==true||student.customClaims?.role!=='student'||student.customClaims?.institutionId!==institutionId?'student_ineligible':null;
 const args={db,institutionId,studentUid,expectedDigest:j.digest,now,timestamp};
 if(issue)return await J.pauseAutomatic({...args,issue})?'paused':'skipped';
 try{const r=await J.scheduledStep({...args,lookupStudent:async()=>student});return r.institutionPaused?'institutionPaused':r.job.status==='running'?'advanced':r.job.status;}
 catch(e){if(e.message==='invalid_wallet_job_conflict')return 'skipped';throw e;}
}
async function sweep({db,lookupUser,now=Date.now(),timestamp,limit=LIMIT}){
 if(!Number.isSafeInteger(now)||now<=0||!Number.isInteger(limit)||limit<1||limit>LIMIT)throw Error('invalid_wallet_worker_request');
 const state=db.collection('foundation_wallet_automation').doc('worker'),before=await state.get(),old=before.exists?before.data():{},cursor=old.cursor??null;
 if(cursor!==null){const p=typeof cursor==='string'?cursor.split('/'):[];if(p.length<2||p.length%2!==0||p.at(-2)!=='academy_wallet_audit_jobs'||p.some(x=>!x)||Buffer.byteLength(cursor)>6144)throw Error('invalid_wallet_worker_cursor');}
 let q=db.collectionGroup('academy_wallet_audit_jobs').where('automatic','==',true).where('status','==','running').orderBy('__name__');
 if(cursor!==null)q=q.startAfter(db.doc(cursor));
 const page=await q.limit(limit).get(),counts={scanned:page.size,advanced:0,complete:0,stale:0,invalid:0,paused:0,institutionPaused:0,skipped:0,failed:0};
 for(const doc of page.docs){try{const outcome=await processCandidate({db,doc,lookupUser,now,timestamp});if(!Object.hasOwn(counts,outcome))throw Error('invalid_worker_outcome');counts[outcome]++;}catch(_){counts.failed++;}}
 // Move past failing documents as well; revisit them on the next sweep cycle.
 const nextCursor=page.size===limit?page.docs.at(-1).ref.path:null;
 await db.runTransaction(async tx=>{const current=await tx.get(state),data=current.exists?current.data():{};if((data.revision??0)!==(old.revision??0))return;tx.set(state,{cursor:nextCursor,revision:(old.revision??0)+1,lastRunAtMs:now,...counts});});
 return counts;
}
async function list({db,auth,input}){
 assertRoot(auth);const keys=['institutionId','cursor','status'];
 if(!input||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k))||(input.cursor!==null&&!hex(input.cursor))||!['all','running','complete','cancelled','stale','repaired','invalid'].includes(input.status))throw Error('invalid_wallet_job_list');
 const institutionId=L.identifier(input.institutionId,L.INST),root=db.collection('institutions').doc(institutionId),col=root.collection('academy_wallet_audit_jobs');
 let q=input.status==='all'?col:col.where('status','==',input.status);q=q.orderBy('__name__');if(input.cursor!==null)q=q.startAfter(input.cursor);
 const page=await q.limit(51).get(),items=page.docs.slice(0,50).map(doc=>{try{const uid=doc.data().studentUid;if(J.refFor(root,uid).path!==doc.ref.path)throw Error('identity');return {key:doc.id,...J.view(J.checked(doc,institutionId,uid))};}catch(_){return {key:doc.id,studentUid:null,status:'corrupt'};}});
 return {items,nextCursor:page.size>50?items.at(-1).key:null,scope:'institution_current_wallet_audit_jobs'};
}
async function status({db,auth,input}){
 assertRoot(auth);if(!input||Object.keys(input).length!==0)throw Error('invalid_wallet_worker_request');
 const s=await db.collection('foundation_wallet_automation').doc('worker').get();if(!s.exists)return {lastRunAtMs:null};const d=s.data();return Object.fromEntries(['lastRunAtMs','scanned','advanced','complete','stale','invalid','paused','institutionPaused','skipped','failed'].map(k=>[k,d[k]??null]));
}
// Explicit selection only: no institution-wide operation without preview/selection.
async function batchStart({db,auth,input,lookupUser,now=Date.now(),timestamp}){
 assertRoot(auth);const keys=['institutionId','studentUids'];
 if(!input||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k))||!Array.isArray(input.studentUids)||input.studentUids.length<1||input.studentUids.length>LIMIT||new Set(input.studentUids).size!==input.studentUids.length)throw Error('invalid_wallet_job_batch');
 const institutionId=L.identifier(input.institutionId,L.INST);
 const requests=input.studentUids.map(studentUid=>J.parse({institutionId,studentUid,action:'start_auto'}));
 const items=[];
 for(const p of requests){try{const u=await lookupUser(p.studentUid);if(!u||u.uid!==p.studentUid||u.disabled||u.emailVerified!==true||u.customClaims?.role!=='student'||u.customClaims?.institutionId!==institutionId){items.push({studentUid:p.studentUid,status:'ineligible'});continue;}
 const {job}=await J.run({db,auth,input:p,lookupStudent:async()=>u,now,timestamp});items.push({studentUid:p.studentUid,status:'queued',jobId:job.jobId});}catch(_){items.push({studentUid:p.studentUid,status:'failed'});}}
 return {items,queued:items.filter(x=>x.status==='queued').length,failed:items.filter(x=>x.status==='failed').length,ineligible:items.filter(x=>x.status==='ineligible').length};
}
module.exports={LIMIT,pathParts,processCandidate,sweep,list,status,batchStart};
