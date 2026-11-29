'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const G=require('./academy_foundation_governance_policy.cjs');
const TYPES=new Set(['incident','risk','decision']);
const SEVERITY=new Set(['low','medium','high','critical']);
const TRANSITIONS={open:['in_review'],in_review:['open','resolved'],resolved:['in_review']};
function text(v,min,max){if(typeof v!=='string'||v.trim().length<min||v.trim().length>max||/[\u0000-\u0008\u000b-\u001f\u007f]/.test(v.replace(/\r\n/g,'\n')))throw Error('invalid_incident_text');return v.trim().replace(/\r\n/g,'\n');}
function exact(input,keys){if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k)))throw Error('invalid_incident_input');}
function validateCreate(input,auth){assertRoot(auth);exact(input,['type','severity','title','description']);if(!TYPES.has(input.type)||!SEVERITY.has(input.severity))throw Error('invalid_incident_classification');return {type:input.type,severity:input.severity,title:text(input.title,3,120),description:text(input.description,5,2000)};}
function id(v){if(typeof v!=='string'||! /^[A-Za-z0-9_-]{1,128}$/.test(v)||/^__.*__$/.test(v))throw Error('invalid_incident_id');return v;}
function validateTransition(input,auth){assertRoot(auth);exact(input,['id','expectedRevision','status','reason']);if(!Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<1||typeof input.status!=='string'||!Object.hasOwn(TRANSITIONS,input.status))throw Error('invalid_incident_transition');return {id:id(input.id),expectedRevision:input.expectedRevision,status:input.status,reason:text(input.reason,5,1000)};}
function assertRevision(current,plan){if(!current||current.revision!==plan.expectedRevision||!Number.isSafeInteger(current.revision)||current.revision<1||current.revision>=Number.MAX_SAFE_INTEGER)throw Error('invalid_incident_conflict');}
function nextIncident(current,plan,actor,now){assertRevision(current,plan);if(!Object.hasOwn(TRANSITIONS,current.status)||!TRANSITIONS[current.status].includes(plan.status))throw Error('invalid_incident_transition');if(current.type==='decision'&&plan.status==='resolved'&&approvalState(current).length!==requiredApprovals(current))throw Error('invalid_incident_approval_required');return {...current,...(current.type==='decision'&&plan.status!=='resolved'?{approvals:[]}:{}),...(current.status==='resolved'?{escalatedDueAtMs:null,escalatedAtMs:null,escalatedBy:null,escalationSource:null}:{}),status:plan.status,revision:current.revision+1,updatedBy:actor,updatedAtMs:now,lastReason:plan.reason,resolvedAtMs:plan.status==='resolved'?now:null};}
function page(input){const limit=input?.limit??20,cursor=input?.cursor??null;if(!Number.isSafeInteger(limit)||limit<1||limit>50)throw Error('invalid_incident_limit');return {limit,cursor:cursor===null?null:id(cursor)};}
// Only platform-root accounts are eligible for ownership; the callable checks live Auth.
function validatePlan(input,auth,now){
 assertRoot(auth);exact(input,['id','expectedRevision','ownerUid','dueAtMs','likelihood','reason']);
 if(!Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<1)throw Error('invalid_incident_conflict');
 if(input.dueAtMs!==null&&(!Number.isSafeInteger(input.dueAtMs)||input.dueAtMs<1||input.dueAtMs>now+366*86400000))throw Error('invalid_incident_due');
 if(input.likelihood!==null&&(!Number.isInteger(input.likelihood)||input.likelihood<1||input.likelihood>5))throw Error('invalid_incident_likelihood');
 return {id:id(input.id),expectedRevision:input.expectedRevision,ownerUid:input.ownerUid===null?null:id(input.ownerUid),dueAtMs:input.dueAtMs,likelihood:input.likelihood,reason:text(input.reason,5,1000)};
}
function assertEligibleOwner(uid,user){if(uid!==null&&(!user||user.uid!==uid||user.disabled||user.emailVerified!==true||user.customClaims?.platformRoot!==true))throw Error('invalid_incident_owner');}
function nextPlan(current,plan,actor,now){
 assertRevision(current,plan);
 if(!['open','in_review'].includes(current.status))throw Error('invalid_incident_closed');
 if(plan.dueAtMs!==null&&plan.dueAtMs!==(current.dueAtMs??null)&&plan.dueAtMs<=now)throw Error('invalid_incident_due');
 if(current.type!=='risk'&&plan.likelihood!==null)throw Error('invalid_incident_likelihood');
 if((current.ownerUid??null)===plan.ownerUid&&(current.dueAtMs??null)===plan.dueAtMs&&(current.likelihood??null)===plan.likelihood)throw Error('invalid_incident_no_change');
 return {...current,...(current.type==='decision'?{approvals:[]}:{}),...((current.dueAtMs??null)!==plan.dueAtMs?{escalatedDueAtMs:null,escalatedAtMs:null,escalatedBy:null,escalationSource:null}:{}),ownerUid:plan.ownerUid,dueAtMs:plan.dueAtMs,likelihood:plan.likelihood,revision:current.revision+1,updatedBy:actor,updatedAtMs:now,lastReason:plan.reason};
}
function planning(row){return {ownerUid:row.ownerUid??null,dueAtMs:row.dueAtMs??null,likelihood:row.likelihood??null};}
function riskScore(row){const weight={low:1,medium:2,high:3,critical:4};return row.type==='risk'&&Number.isInteger(row.likelihood)&&row.likelihood>=1&&row.likelihood<=5&&Object.hasOwn(weight,row.severity)?weight[row.severity]*row.likelihood:null;}
function historyPage(input,auth){assertRoot(auth);if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['id','limit','beforeRevision'].includes(k)))throw Error('invalid_incident_input');const limit=input.limit??20,beforeRevision=input.beforeRevision??null;if(!Number.isInteger(limit)||limit<1||limit>50||(beforeRevision!==null&&(!Number.isSafeInteger(beforeRevision)||beforeRevision<2)))throw Error('invalid_incident_history_cursor');return {id:id(input.id),limit,beforeRevision};}
// Approval is bound to the current review cycle and plan. Legacy rows start empty.
function requiredApprovals(row){
 const n=row.requiredApprovals??2;
 if(!Number.isSafeInteger(n)||n<2||n>5)throw Error('invalid_incident_approval_integrity');return n;
}
function assignedStages(row){return row.approvalStageUids==null?null:G.stageUids(row.approvalStageUids,requiredApprovals(row));}
function approvalState(row){
 const list=row.approvals??[];
 if(!Array.isArray(list)||list.length>requiredApprovals(row)||list.some((a,i)=>!a||typeof a.actor!=='string'||a.actor===row.createdBy||!Number.isSafeInteger(a.atMs)||a.stage!==i+1)||new Set(list.map(a=>a.actor)).size!==list.length)throw Error('invalid_incident_approval_integrity');
 const groups=assignedStages(row);if(groups&&list.some((a,i)=>!groups[i].uids.includes(a.actor)))throw Error('invalid_incident_approval_integrity');
 return list;
}
function validateReviewAction(input,auth){assertRoot(auth);exact(input,['id','expectedRevision','action','reason']);if(!Number.isSafeInteger(input.expectedRevision)||input.expectedRevision<1||!['approve','reject','escalate'].includes(input.action))throw Error('invalid_incident_action');return {id:id(input.id),expectedRevision:input.expectedRevision,action:input.action,reason:text(input.reason,5,1000)};}
function nextReviewAction(current,plan,actor,now){
 assertRevision(current,plan);
 const next={...current,revision:current.revision+1,updatedAtMs:now,updatedBy:actor,lastReason:plan.reason};
 if(plan.action==='escalate'){
  if(!['open','in_review'].includes(current.status)||!Number.isSafeInteger(current.dueAtMs)||current.dueAtMs<1||current.dueAtMs>now||current.escalatedDueAtMs===current.dueAtMs)throw Error('invalid_incident_escalation');
  return {...next,escalatedDueAtMs:current.dueAtMs,escalatedAtMs:now,escalatedBy:actor,escalationSource:'manual'};
 }
 if(current.type!=='decision'||current.status!=='in_review'||!current.createdBy||current.createdBy===actor)throw Error('invalid_incident_approver');
 const approvals=approvalState(current);
 if(plan.action==='reject'&&assignedStages(current)&&!assignedStages(current).flatMap(g=>g.uids).includes(actor))throw Error('invalid_incident_approver');
 if(plan.action==='reject')return {...next,status:'open',approvals:[],resolvedAtMs:null};
 const groups=assignedStages(current);
 if(approvals.length>=requiredApprovals(current)||approvals.some(a=>a.actor===actor)||(groups&&!groups[approvals.length].uids.includes(actor)))throw Error('invalid_incident_approver');
 return {...next,approvals:[...approvals,{stage:approvals.length+1,actor,atMs:now}]};
}
function reviewDetails(row){return {requiredApprovals:row.type==='decision'?requiredApprovals(row):null,...(row.type==='decision'&&row.approvalStageUids?{approvalStageUids:assignedStages(row)}:{}),approvals:row.type==='decision'?approvalState(row):[],escalatedAtMs:row.escalatedAtMs??null,escalatedDueAtMs:row.escalatedDueAtMs??null,escalatedBy:row.escalatedBy??null,escalationSource:row.escalationSource??null};}
function historyEvent(kind,row,actor,now,reason,before){return {kind,revision:row.revision,actor,atMs:now,reason:reason??null,before:before?{status:before.status,...planning(before),...reviewDetails(before)}:null,after:{status:row.status,...planning(row),...reviewDetails(row)}};}
function publicRow(id,row,now=Date.now()){return {id,type:row.type,severity:row.severity,title:row.title,description:row.description,status:row.status,revision:row.revision,createdAtMs:row.createdAtMs,updatedAtMs:row.updatedAtMs,lastReason:row.lastReason??null,resolvedAtMs:row.resolvedAtMs??null,...planning(row),...reviewDetails(row),createdBy:row.createdBy??null,riskScore:riskScore(row),overdue:row.status!=='resolved'&&Number.isSafeInteger(row.dueAtMs)&&row.dueAtMs>0&&row.dueAtMs<=now};}
module.exports={validateCreate,validateTransition,nextIncident,page,publicRow,validatePlan,assertEligibleOwner,nextPlan,planning,riskScore,historyPage,historyEvent,validateReviewAction,nextReviewAction,reviewDetails,requiredApprovals};
