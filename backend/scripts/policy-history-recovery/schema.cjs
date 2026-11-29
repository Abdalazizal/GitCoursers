'use strict';
const crypto=require('node:crypto'),P=require('../../functions/academy_institution_participation_policy.cjs'),A=require('../../functions/academy_assistant_policy.cjs'),S=require('../../functions/academy_certificate_share_policy.cjs'),C=require('../../functions/academy_recognition_catalog.cjs'),K=require('../../functions/academy_calendar_push_policy.cjs'),R=require('../../functions/academy_recommendation_policy_history.cjs'),B=require('../../functions/academy_institution_policy_bundle.cjs'),{digest}=require('../../functions/academy_prerequisite_receipt.cjs');
const bad=()=>{throw Error('policy_archive_schema');};
function fields(row,required,optional=[]){if(!row||required.some(k=>!Object.hasOwn(row,k))||Object.keys(row).some(k=>!required.includes(k)&&!optional.includes(k)))bad();}
const actor=v=>{if(typeof v!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(v))bad();};
const hash=(inst,policy,who,why)=>crypto.createHash('sha256').update(JSON.stringify([inst,policy,who,why])).digest('hex');
function revision(id,n){if(!Number.isSafeInteger(n)||n<1||id!==String(n))bad();}
function ms(n){if(!Number.isSafeInteger(n)||n<1)bad();}
function validate(section,id,row,inst){
 switch(section){
 case 'catalog':{const keys=['revision','boardEnabled','levels','badges'];fields(row,keys,['updatedAt','updatedBy']);C.validate(Object.fromEntries(keys.map(k=>[k,row[k]])));if(Object.hasOwn(row,'updatedBy'))actor(row.updatedBy);break;}
 case 'share':S.validate(row);break;
 case 'participation':P.validate(row);break;
 case 'assistant':A.validate(row);break;
 case 'calendarPush':K.validate(row);break;
 case 'recommendations':R.validate(row,inst,row.revision);break;
 case 'catalogHistory':fields(row,['revision','catalog','actor','atMs'],['at']);revision(id,row.revision);if(C.validate(row.catalog).revision!==row.revision)bad();actor(row.actor);ms(row.atMs);break;
 case 'shareHistory':case 'assistantHistory':{fields(row,['policy','actor','reason','digest'],section==='shareHistory'?['createdAt']:[]);const policy=(section==='shareHistory'?S:A).validate(row.policy);revision(id,policy.revision);actor(row.actor);if(!P.validReason(row.reason)||row.digest!==hash(inst,policy,row.actor,row.reason))bad();break;}
 case 'participationHistory':{fields(row,['institutionId','policy','actor','reason','digest'],['createdAt']);const policy=P.validate(row.policy);revision(id,policy.revision);actor(row.actor);if(row.institutionId!==inst||!P.validReason(row.reason)||row.digest!==digest({institutionId:inst,policy,actor:row.actor,reason:row.reason}))bad();break;}
 case 'recommendationHistory':revision(id,row.revision);R.validate(row,inst,row.revision);break;
 case 'policyBackups':fields(row,['schema','id','institutionId','settings','createdAtMs','actor']);actor(row.actor);B.check({id:inst},id,row);break;
 case 'recognitionBackups':{fields(row,['schemaVersion','backupId','institutionId','catalog','createdAtMs','actor']);const catalog=C.validate(row.catalog);actor(row.actor);ms(row.createdAtMs);if(row.schemaVersion!==1||row.backupId!==id||row.institutionId!==inst||id!==digest({schemaVersion:1,institutionId:inst,catalog}))bad();break;}
 default:bad();
 }
 return row;
}
module.exports={validate};
