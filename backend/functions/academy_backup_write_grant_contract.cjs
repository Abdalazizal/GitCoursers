'use strict';
const {createHash}=require('node:crypto');
const I=require('./academy_institution_participation_policy.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const DAY=86400000;
const scope='create_policy_backup';
const uid=v=>{if(typeof v!=='string'||/^__.*__$/.test(v))throw Error('invalid_grant_uid');return L.identifier(v,L.UID);};
const inst=v=>{if(typeof v!=='string'||/^__.*__$/.test(v))throw Error('invalid_grant_institution');return L.identifier(v,L.INST);};
const keys=['schema','institutionId','uid','revision','scope','active','issuedAtMs','expiresAtMs','actor','reason'];
const digest=row=>createHash('sha256').update(JSON.stringify(keys.map(k=>row[k]))).digest('hex');
function seal(row){return {...row,digest:digest(row)};}
function validate(row,institution,target){if(!I.exact(row,[...keys,'digest'])||row.schema!==1||row.scope!==scope||row.institutionId!==institution||row.uid!==target||!Number.isSafeInteger(row.revision)||row.revision<1||typeof row.active!=='boolean'||!Number.isSafeInteger(row.issuedAtMs)||row.issuedAtMs<1||!Number.isSafeInteger(row.expiresAtMs)||row.expiresAtMs<row.issuedAtMs||row.expiresAtMs-row.issuedAtMs>30*DAY||row.active&&row.expiresAtMs===row.issuedAtMs||!row.active&&row.expiresAtMs!==row.issuedAtMs||!I.validReason(row.reason)||row.digest!==digest(row))throw Error('invalid_backup_write_grant_integrity');uid(row.actor);uid(target);inst(institution);return row;}
function request(auth,p){assertRoot(auth);const fields={get:[],grant:['expectedRevision','days','reason'],revoke:['expectedRevision','reason']};if(!p||!Object.hasOwn(fields,p.action)||!I.exact(p,['action','institutionId','uid',...fields[p.action]]))throw Error('invalid_backup_write_grant_request');const result={...p,institutionId:inst(p.institutionId),uid:uid(p.uid)};if(result.uid===auth.uid)throw Error('invalid_backup_write_grant_self');if(p.action!=='get'&&(!Number.isSafeInteger(p.expectedRevision)||p.expectedRevision<0||p.expectedRevision>=Number.MAX_SAFE_INTEGER||!I.validReason(p.reason)))throw Error('invalid_backup_write_grant_request');if(p.action==='grant'&&(!Number.isInteger(p.days)||p.days<1||p.days>30))throw Error('invalid_backup_write_grant_request');return result;}
function eligible(user,target,institution){return user?.uid===target&&user.disabled!==true&&user.emailVerified===true&&user.customClaims?.role==='admin'&&user.customClaims?.institutionId===institution&&user.customClaims?.platformRoot!==true;}
function active(row,now){return !!row&&row.active===true&&row.issuedAtMs<=now&&now<row.expiresAtMs;}
module.exports={DAY,scope,uid,inst,seal,validate,request,eligible,active};
