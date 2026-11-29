'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const DEFAULT=Object.freeze({revision:0,approvalStages:2,riskThreshold:15,autoEscalation:false,graceMinutes:0});
const keys=Object.keys(DEFAULT);
const OPTIONAL=['riskMatrix','approvalStageUids'];
const SEVERITIES=['low','medium','high','critical'];
const DEFAULT_MATRIX=Object.freeze(Array.from({length:20},(_,i)=>(Math.floor(i/5)+1)*(i%5+1)));
function matrix(v=DEFAULT_MATRIX){
 if(!Array.isArray(v)||v.length!==20||v.some((n,i)=>!Number.isSafeInteger(n)||n<1||n>20||(i%5>0&&n<v[i-1])||(i>=5&&n<v[i-5])))throw Error('invalid_governance_risk_matrix');
 return [...v];
}
function stageUids(v,stages){
 if(!Array.isArray(v)||v.length!==stages||v.some(group=>!group||Object.keys(group).length!==1||!Array.isArray(group.uids)||group.uids.length<1||group.uids.length>10||group.uids.some(uid=>typeof uid!=='string'||! /^[A-Za-z0-9_-]{1,128}$/.test(uid)||/^__.*__$/.test(uid))))throw Error('invalid_governance_stage_owners');
 const flat=v.flatMap(g=>g.uids);if(new Set(flat).size!==flat.length)throw Error('invalid_governance_stage_owners');return v.map(group=>({uids:[...group.uids]}));
}
function score(row,policy=DEFAULT){const index=SEVERITIES.indexOf(row.severity);return row.type==='risk'&&index>=0&&Number.isInteger(row.likelihood)&&row.likelihood>=1&&row.likelihood<=5?matrix(policy.riskMatrix)[index*5+row.likelihood-1]:null;}
function assertLive(uid,user){if(!user||user.uid!==uid||user.disabled||user.emailVerified!==true||user.customClaims?.platformRoot!==true)throw Error('invalid_governance_stage_owner_inactive');}

const ref=db=>db.collection('foundation_policies').doc('incident_governance');
function validate(row){
 const n=(k,min,max)=>Number.isSafeInteger(row?.[k])&&row[k]>=min&&row[k]<=max;
 if(!n('revision',0,Number.MAX_SAFE_INTEGER)||!n('approvalStages',2,5)||!n('riskThreshold',1,20)||!n('graceMinutes',0,10080)||typeof row?.autoEscalation!=='boolean')throw Error('invalid_governance_policy');
 const result=Object.fromEntries(keys.map(k=>[k,row[k]]));
 if(row.riskMatrix!==undefined){const m=matrix(row.riskMatrix);if(m.some((n,i)=>n!==DEFAULT_MATRIX[i]))result.riskMatrix=m;}
 if(row.approvalStageUids!==undefined&&row.approvalStageUids!==null)result.approvalStageUids=stageUids(row.approvalStageUids,row.approvalStages);
 return result;
}
function fromSnapshot(snap){return snap.exists?validate(snap.data()):{...DEFAULT};}
async function save({db,auth,input,timestamp,lookupOwner}){
 const actor=assertRoot(auth);
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!keys.includes(k)&&!OPTIONAL.includes(k))||keys.some(k=>!Object.hasOwn(input,k)))throw Error('invalid_governance_policy');
 const requested=validate(input);
 return db.runTransaction(async tx=>{const target=ref(db),before=fromSnapshot(await tx.get(target));
  if(before.revision!==requested.revision||before.revision===Number.MAX_SAFE_INTEGER)throw Error('invalid_governance_policy_conflict');
  // Legacy clients cannot silently remove newer controls. Explicit null clears stage assignment.
  const policy=validate({...requested,...(!Object.hasOwn(input,'riskMatrix')&&before.riskMatrix?{riskMatrix:before.riskMatrix}:{}),...(!Object.hasOwn(input,'approvalStageUids')&&before.approvalStageUids?{approvalStageUids:before.approvalStageUids}:{}),revision:before.revision+1});
  if(policy.approvalStageUids){if(typeof lookupOwner!=='function')throw Error('invalid_governance_stage_owner_lookup');for(const uid of policy.approvalStageUids.flatMap(g=>g.uids))assertLive(uid,await lookupOwner(uid));}
  tx.set(target,{...policy,updatedBy:actor,updatedAt:timestamp()});
  tx.create(db.collection('foundation_audit').doc(),{actor,action:'incident_governance_policy_updated',target:'incident_governance',revision:policy.revision,before,after:policy,createdAt:timestamp()});return {policy};
 });
}
module.exports={DEFAULT,DEFAULT_MATRIX,OPTIONAL,matrix,stageUids,score,assertLive,ref,validate,fromSnapshot,save};
