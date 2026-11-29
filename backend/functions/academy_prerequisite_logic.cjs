'use strict';
/** Institution-scoped, independently reviewed instructional access policies.
 * Never rely on client-supplied completion, marks or bypass assertions.
 */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const POLICY=/^pr_[A-Za-z0-9_-]{22}$/;
const TYPES=new Set(['lesson','unit','course','quiz','assignment','competency','official_exam','certificate','equivalency']);
const TARGETS=new Set(['lesson','unit','course']);
const STRATEGIES=new Set(['all','any','at_least']);
const EFFECTS=new Set(['block','hide','advisory']);
const STATES=new Set(['draft','submitted','rejected','published','retired']);
const MAX_CONDITIONS=16;
const cleanId=x=>L.identifier(x);
function digest(row){const {createdAt,updatedAt,...data}=row;return createHash('sha256').update(JSON.stringify(data)).digest('hex');}
function policyId(x){if(typeof x!=='string'||!POLICY.test(x))throw Error('invalid_prerequisite_policy_id');return x;}
function isoDay(x){return L.date(x??'');}
function profile(input){
  if(!input||typeof input!=='object'||Array.isArray(input))throw Error('invalid_prerequisite_profile');
  if(Object.keys(input).some(k=>!['title','description','targetType','targetId','cohortId',
      'strategy','requiredCount','effect','startOn','endOn','conditions','replacesPolicyId'].includes(k)))
    throw Error('invalid_prerequisite_profile');
  const title=input.title,description=input.description??'';
  if(typeof title!=='string'||title.trim().length<3||title.length>160||
    typeof description!=='string'||description.length>1500||!TARGETS.has(input.targetType)||
    !STRATEGIES.has(input.strategy)||!EFFECTS.has(input.effect))
    throw Error('invalid_prerequisite_profile');
  const targetId=cleanId(input.targetId),cohortId=input.cohortId?cleanId(input.cohortId):'';
  const startOn=isoDay(input.startOn),endOn=isoDay(input.endOn);
  if(startOn&&endOn&&startOn>endOn)throw Error('invalid_prerequisite_window');
  const raw=input.conditions;
  if(!Array.isArray(raw)||raw.length<1||raw.length>MAX_CONDITIONS)
    throw Error('invalid_prerequisite_conditions');
  const conditions=raw.map((c,i)=>{
    if(!c||typeof c!=='object'||Array.isArray(c)||
      Object.keys(c).some(k=>!['type','id','minScore'].includes(k))||!TYPES.has(c.type))
      throw Error('invalid_prerequisite_condition');
    const id=cleanId(c.id),minScore=c.minScore??(c.type==='official_exam'||c.type==='quiz'?60:100);
    if(!Number.isSafeInteger(minScore)||minScore<0||minScore>100||
      !['quiz','official_exam'].includes(c.type)&&c.minScore!==undefined&&c.minScore!==100)
      throw Error('invalid_prerequisite_score');
    if(c.type===input.targetType&&id===targetId||c.type==='lesson'&&input.targetType==='unit'&&id===targetId)
      throw Error('prerequisite_self_dependency');
    return {type:c.type,id,minScore};
  });
  if(new Set(conditions.map(c=>`${c.type}\0${c.id}`)).size!==conditions.length)
    throw Error('prerequisite_duplicate_condition');
  const requiredCount=input.strategy==='at_least'?input.requiredCount:input.strategy==='all'?conditions.length:1;
  if(!Number.isSafeInteger(requiredCount)||requiredCount<1||requiredCount>conditions.length)
    throw Error('invalid_prerequisite_count');
  const replacesPolicyId=input.replacesPolicyId?policyId(input.replacesPolicyId):'';
  return {title:title.trim(),description:description.trim(),targetType:input.targetType,targetId,
    cohortId,strategy:input.strategy,requiredCount,effect:input.effect,startOn,endOn,conditions,replacesPolicyId};
}
function verify(row,id,inst,courseId){
  if(!row||row.policyId!==id||row.institutionId!==inst||row.courseId!==courseId||
    !STATES.has(row.status)||!Number.isSafeInteger(row.revision)||row.revision<1||
    typeof row.ownerUid!=='string'||row.ownerUid.length<1||
    JSON.stringify(profile({title:row.title,description:row.description,targetType:row.targetType,
      targetId:row.targetId,cohortId:row.cohortId,strategy:row.strategy,requiredCount:row.requiredCount,
      effect:row.effect,startOn:row.startOn,endOn:row.endOn,conditions:row.conditions,
      replacesPolicyId:row.replacesPolicyId}))!==JSON.stringify(Object.fromEntries(
      ['title','description','targetType','targetId','cohortId','strategy','requiredCount',
        'effect','startOn','endOn','conditions','replacesPolicyId'].map(k=>[k,row[k]]))))
    throw Error('prerequisite_policy_integrity_failed');
  return row;
}
function evaluate(policy,results,day,exemption=false){
  if(!policy||policy.status!=='published')return {allowed:true,reason:'no_active_policy',missing:[]};
  if(day&&(policy.startOn&&day<policy.startOn||policy.endOn&&day>policy.endOn))
    return {allowed:true,reason:'outside_policy_window',missing:[]};
  if(exemption)return {allowed:true,reason:'approved_exemption',missing:[]};
  if(!Array.isArray(results)||results.length!==policy.conditions.length||
    !results.every(x=>typeof x==='boolean'))throw Error('invalid_verified_evidence');
  const met=results.filter(Boolean).length;
  const satisfied=met>=policy.requiredCount;
  const allowed=satisfied||policy.effect==='advisory';
  return {allowed,satisfied,reason:satisfied?'requirements_met':policy.effect==='advisory'?
    'advisory_only':'prerequisites_missing',effect:policy.effect,
    met,required:policy.requiredCount,
    missing:policy.conditions.filter((_,i)=>!results[i]).map(c=>({type:c.type,id:c.id})),
    policyId:policy.policyId,revision:policy.revision};
}
function cycles(policies){
  const adjacency=new Map();
  for(const p of policies){
    if(p.status!=='published'&&p.status!=='submitted')continue;
    const target=`${p.targetType}:${p.targetId}`;
    const outgoing=adjacency.get(target)||[];
    for(const c of p.conditions)if(TARGETS.has(c.type))outgoing.push(`${c.type}:${c.id}`);
    adjacency.set(target,outgoing);
  }
  const pending=new Set(),complete=new Set();
  function visit(n){if(pending.has(n))return true;if(complete.has(n))return false;
    pending.add(n);for(const v of adjacency.get(n)||[])if(visit(v))return true;
    pending.delete(n);complete.add(n);return false;}
  return [...adjacency.keys()].some(visit);
}
function publicRow(row){return {policyId:row.policyId,courseId:row.courseId,title:row.title,
  description:row.description,targetType:row.targetType,targetId:row.targetId,
  cohortId:row.cohortId,strategy:row.strategy,requiredCount:row.requiredCount,
  effect:row.effect,startOn:row.startOn,endOn:row.endOn,conditions:row.conditions,
  status:row.status,revision:row.revision,ownerUid:row.ownerUid,
  reviewerUid:row.reviewerUid||null,replacesPolicyId:row.replacesPolicyId||''};}
module.exports={profile,verify,evaluate,cycles,digest,publicRow,policyId,MAX_CONDITIONS,TYPES,TARGETS};
