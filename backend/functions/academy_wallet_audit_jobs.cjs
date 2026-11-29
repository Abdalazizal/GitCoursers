'use strict';
// Resumable audit of immutable wallet receipts, ordered by document ID so missing
// revision fields are not silently excluded. No client-supplied totals or cursors.
const {createHash,randomUUID}=require('node:crypto');
const W=require('./academy_participation_wallet.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const PAGE=200,MAX=100000,TTL=86400000;
const canonical=v=>Array.isArray(v)?v.map(canonical):v&&typeof v==='object'?Object.fromEntries(Object.keys(v).sort().map(k=>[k,canonical(v[k])])):v;
const hash=v=>createHash('sha256').update(JSON.stringify(canonical(v))).digest('hex');
const num=n=>Number.isSafeInteger(n)&&n>=0;
const id=v=>typeof v==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(v)&&!/^__.*__$/.test(v);
const hex=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const fields=['points','assignmentCount','quizCount','revision'];
const totals=r=>Object.fromEntries(fields.map(k=>[k,r[k]]));
const zero=()=>({points:0,assignmentCount:0,quizCount:0,revision:0});
const refFor=(root,uid)=>root.collection('academy_wallet_audit_jobs').doc(hash(uid));
function head(s,inst,uid){const r=s.exists?s.data():{institutionId:inst,studentUid:uid,...zero()};if(r.institutionId!==inst||r.studentUid!==uid||fields.some(k=>!num(r[k]))||r.revision>MAX)throw Error('invalid_wallet_job_head');return {exists:s.exists,...totals(r)};}
function seal(j){const {digest,...body}=j;return {...body,digest:hash(body)};}
function checked(s,inst,uid){if(!s.exists)return null;const j=s.data();if(!id(uid)||j.institutionId!==inst||j.studentUid!==uid||!id(j.jobId)||!num(j.version)||!num(j.startedAtMs)||!num(j.updatedAtMs)||(j.studentInitiated!==undefined&&typeof j.studentInitiated!=='boolean')||(j.studentInitiated===true&&(!num(j.studentPolicyRevision)||j.studentPolicyRevision<1))||(j.automatic!==undefined&&typeof j.automatic!=='boolean')||(j.automatic===true&&!id(j.automationBy))||!['running','complete','cancelled','stale','repaired','invalid'].includes(j.status)||!j.baseline||typeof j.baseline.exists!=='boolean'||fields.some(k=>!num(j.baseline[k]))||!num(j.baseline.revision)||j.baseline.revision>MAX||!j.computed||fields.some(k=>!num(j.computed[k]))||j.computed.revision>j.baseline.revision||j.computed.assignmentCount+j.computed.quizCount!==j.computed.revision||j.computed.points>j.computed.revision*100||(j.cursor!==null&&!hex(j.cursor))||typeof j.bits!=='string'||Buffer.from(j.bits,'base64').length!==Math.ceil(j.baseline.revision/8)||!hex(j.chain)||j.digest!==seal(j).digest)throw Error('invalid_wallet_job_integrity');return j;}
function view(j){if(!j)return null;const {bits,chain,...rest}=j;return {...rest,matches:j.status==='repaired'?true:j.status==='complete'?fields.every(k=>j.baseline[k]===j.computed[k]):null,maxEvents:MAX,pageSize:PAGE};}
function parse(input){const common=['institutionId','studentUid','action'];const action=input?.action;const keys=action==='get'||action==='start'||action==='start_auto'?common:action==='repair'?[...common,'expectedDigest','reason']:action==='automation'?[...common,'expectedDigest','enabled']:[...common,'expectedDigest'];if(!input||typeof input!=='object'||Array.isArray(input)||!['get','start','start_auto','automation','step','cancel','repair'].includes(action)||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k))||!id(input.studentUid)||(!['get','start','start_auto'].includes(action)&&!hex(input.expectedDigest))||(action==='automation'&&typeof input.enabled!=='boolean')||(action==='repair'&&(typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500||/[\x00-\x1f\x7f]/.test(input.reason))))throw Error('invalid_wallet_job_request');return {...input,institutionId:L.identifier(input.institutionId,L.INST)};}
async function run({db,auth,input,lookupStudent,now=Date.now(),timestamp,makeId=randomUUID}){
 return execute({db,actor:assertRoot(auth),p:parse(input),lookupStudent,now,timestamp,makeId});
}
async function execute({db,actor,p,lookupStudent,now,timestamp,makeId=randomUUID,scheduled=false,studentMode=false}){
 const uid=p.studentUid,root=db.collection('institutions').doc(p.institutionId);if(!num(now)||now===0)throw Error('invalid_wallet_job_clock');
 const user=await lookupStudent(uid);if(!user||user.uid!==uid||user.customClaims?.institutionId!==root.id||user.customClaims?.role!=='student'||(studentMode&&(user.disabled||user.emailVerified!==true)))throw Error('invalid_wallet_job_owner');
 const {profile,events}=W.refs(root,uid),ref=refFor(root,uid);
 return db.runTransaction(async tx=>{
  const j=checked(await tx.get(ref),root.id,uid);if(scheduled&&(!j||j.automatic!==true||j.status!=='running'||j.digest!==p.expectedDigest))throw Error('invalid_wallet_job_conflict');if(p.action==='get')return {job:view(j)};
  if(scheduled&&await require('./academy_wallet_automation_policy.cjs').paused(tx,root))return {job:view(j),institutionPaused:true};
  const profileSnapshot=await tx.get(profile),current=head(profileSnapshot,root.id,uid);
  let selfPolicy=null,quota=null,quotaDay=null;
  if(studentMode){
   // No student path to repair, cancel, enable automation, or change other accounts.
   if(actor!==uid||!['start','step'].includes(p.action))throw Error('invalid_wallet_self_audit_action');
   const S=require('./academy_wallet_self_audit_policy.cjs');selfPolicy=await S.read(tx,root);
   if(!selfPolicy.enabled)throw Error('invalid_wallet_self_audit_disabled');
   if(!current.exists||current.revision<=2000||current.revision>selfPolicy.maxEvents)throw Error('invalid_wallet_self_audit_capacity');
   W.validateProfile(profileSnapshot.data(),root.id,uid);
   if(p.action==='step'){
    if(j?.studentInitiated!==true||j.automatic===true||j.studentPolicyRevision!==selfPolicy.revision)throw Error('invalid_wallet_self_audit_authorization');
    if(now-j.updatedAtMs<2000)throw Error('invalid_wallet_self_audit_throttle');
   }else{
    // Do not replace a current administrator job or consume quota on retry.
    if(j?.status==='running'&&now>=j.startedAtMs&&now-j.startedAtMs<TTL&&hash(j.baseline)===hash(current)){
     if(j.studentInitiated===true&&j.studentPolicyRevision===selfPolicy.revision&&j.automatic!==true)return {job:view(j)};
     throw Error('invalid_wallet_self_audit_active_job');
    }
    // An unchanged completed/repaired audit can already be used for awards.
    if(j){const eligibility=require('./academy_wallet_verified_balance.cjs').assess(j,current,current.exists,now);if(eligibility==='verified')return {job:view(j)};if(eligibility==='needs_repair')throw Error('invalid_wallet_self_audit_needs_repair');}
    quota=S.quotaRef(root,uid);quotaDay=S.checkQuota(await tx.get(quota),root.id,uid,now);
   }
  }
  const audit=(action,job,extra={})=>tx.create(db.collection('foundation_audit').doc(),{actor,action,institutionId:root.id,studentUid:uid,jobId:job.jobId,jobDigest:job.digest,...extra,createdAt:timestamp()});
  const save=(job,action,extra={})=>{const next=seal(job.status==='running'?job:{...job,automatic:false,automationBy:null});tx.set(ref,next);if(action)audit(action,next,extra);return {job:view(next)};};
  if(p.action==='start'||p.action==='start_auto'){
   if(j?.status==='running'&&now>=j.startedAtMs&&now-j.startedAtMs<TTL&&hash(j.baseline)===hash(current)){if(p.action==='start_auto'&&j.automatic!==true)return save({...j,version:j.version+1,updatedAtMs:now,automatic:true,automationBy:actor,automationIssue:null,...(j.studentInitiated===true?{studentInitiated:false}:{})},'wallet_audit_automation_changed',{enabled:true});return {job:view(j)};}
   const next={institutionId:root.id,studentUid:uid,jobId:makeId(),version:1,status:'running',startedAtMs:now,updatedAtMs:now,baseline:current,computed:zero(),cursor:null,bits:Buffer.alloc(Math.ceil(current.revision/8)).toString('base64'),chain:hash([root.id,uid,current]),failure:null,automatic:p.action==='start_auto',automationBy:p.action==='start_auto'?actor:null,...(studentMode?{studentInitiated:true,studentPolicyRevision:selfPolicy.revision}:{})};
   if(studentMode)tx.set(quota,{institutionId:root.id,studentUid:uid,day:quotaDay});
   return save(next,'wallet_audit_job_started');
  }
  if(!j||j.digest!==p.expectedDigest)throw Error('invalid_wallet_job_conflict');
  const update={...j,version:j.version+1,updatedAtMs:now};
  if(p.action==='automation'){if(j.status!=='running'||now<j.startedAtMs)throw Error('invalid_wallet_job_state');if(now-j.startedAtMs>=TTL||hash(current)!==hash(j.baseline))return save({...update,status:'stale',automatic:false,failure:'wallet_changed_or_expired'},'wallet_audit_job_stale');if((j.automatic===true)===p.enabled)return {job:view(j)};return save({...update,automatic:p.enabled,automationBy:p.enabled?actor:null,automationIssue:null,...(p.enabled&&j.studentInitiated===true?{studentInitiated:false}:{})},'wallet_audit_automation_changed',{enabled:p.enabled});}
  if(p.action==='cancel'){if(!['running','complete'].includes(j.status))throw Error('invalid_wallet_job_state');return save({...update,status:'cancelled'},'wallet_audit_job_cancelled');}
  if(!['running','complete'].includes(j.status)||now<j.startedAtMs)throw Error('invalid_wallet_job_state');
  if(now-j.startedAtMs>=TTL||hash(current)!==hash(j.baseline))return save({...update,status:'stale',failure:'wallet_changed_or_expired'},'wallet_audit_job_stale');
  if(p.action==='repair'){
   if(j.status!=='complete'||!current.exists)throw Error('invalid_wallet_job_state');
   if(fields.every(k=>current[k]===j.computed[k]))return {job:view(j)};
   const next=W.validateProfile({institutionId:root.id,studentUid:uid,...j.computed},root.id,uid);
   // Receipt immutability is enforced by the normal application; out-of-band
   // administrative edits are not a supported concurrent writer.
   tx.set(profile,{...profileSnapshot.data(),...next,updatedAt:timestamp()});return save({...update,status:'repaired'},'wallet_audit_job_repaired',{before:current,after:j.computed,reason:p.reason.trim()});
  }
  if(j.status!=='running')throw Error('invalid_wallet_job_state');
  let q=events.orderBy('__name__');if(j.cursor!==null)q=q.startAfter(j.cursor);
  const page=await tx.get(q.limit(PAGE+1)),bits=Buffer.from(j.bits,'base64'),computed={...j.computed};let cursor=j.cursor,chain=j.chain;
  try{
   for(const d of page.docs.slice(0,PAGE)){
    const r=W.validateEvent(d.data(),d.id,root.id,uid),idx=r.walletRevision-1;
    if(idx>=current.revision||(bits[idx>>3]&(1<<(idx%8))))throw Error('duplicate_or_out_of_range_revision');
    bits[idx>>3]|=1<<(idx%8);computed.revision++;computed.points+=r.points;computed[r.kind==='assignment'?'assignmentCount':'quizCount']++;cursor=d.id;chain=hash([chain,d.id,r.walletRevision,r.kind,r.activityId,r.courseId,r.lessonId,r.evidenceId,r.evidenceRevision,r.points,r.policyRevision,r.policySource??null,r.origin??null,r.awardedAtMs]);
   }
   if(page.size<=PAGE&&computed.revision!==current.revision)throw Error('missing_receipts');
  }catch(e){return save({...update,status:'invalid',failure:['duplicate_or_out_of_range_revision','missing_receipts'].includes(e.message)?e.message:'invalid_receipt'},'wallet_audit_job_invalid');}
  const done=page.size<=PAGE;
  return save({...update,computed,cursor,bits:bits.toString('base64'),chain,status:done?'complete':'running'},done?'wallet_audit_job_completed':null);
 });
}
// A scheduler may only advance an explicitly opted-in job. It cannot repair balances.
async function scheduledStep({db,institutionId,studentUid,expectedDigest,lookupStudent,now=Date.now(),timestamp}){
 const p=parse({institutionId,studentUid,expectedDigest,action:'step'});
 return execute({db,actor:'system:wallet_audit',p,lookupStudent,now,timestamp,scheduled:true});
}
async function pauseAutomatic({db,institutionId,studentUid,expectedDigest,issue,now=Date.now(),timestamp}){
 if(!['authorizer_ineligible','student_ineligible'].includes(issue))throw Error('invalid_wallet_job_issue');
 const p=parse({institutionId,studentUid,expectedDigest,action:'step'}),root=db.collection('institutions').doc(p.institutionId),ref=refFor(root,studentUid);
 return db.runTransaction(async tx=>{const j=checked(await tx.get(ref),root.id,studentUid);if(!j||j.digest!==expectedDigest||j.status!=='running'||j.automatic!==true)return false;
 const next=seal({...j,automatic:false,automationBy:null,automationIssue:issue,version:j.version+1,updatedAtMs:now});tx.set(ref,next);tx.create(db.collection('foundation_audit').doc(),{actor:'system:wallet_audit',action:'wallet_audit_automation_paused',institutionId,studentUid,jobId:j.jobId,jobDigest:next.digest,issue,createdAt:timestamp()});return true;});
}
async function selfStep({db,auth,input,lookupStudent,now=Date.now(),timestamp,makeId=randomUUID}){
 const keys=input?.action==='start'?['institutionId','action']:['institutionId','action','expectedDigest'];
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k))||!['start','step'].includes(input.action))throw Error('invalid_wallet_self_audit_request');
 const p=parse({...input,studentUid:auth?.uid});L.member(auth,p.institutionId,['student']);
 return execute({db,actor:auth.uid,p,lookupStudent,now,timestamp,makeId,studentMode:true});
}
module.exports={PAGE,MAX,TTL,refFor,parse,run,scheduledStep,pauseAutomatic,checked,view,selfStep};
