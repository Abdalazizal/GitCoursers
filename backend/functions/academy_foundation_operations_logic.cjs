'use strict';
const {assertRoot,assertId}=require('./academy_foundation_admin_logic.cjs');
const ID=/^[a-z][a-z0-9_-]{1,63}$/;
const {isIP}=require('node:net');
const OP_STATUSES=new Set(['pending','failed','completed']);
const STALE_AFTER_MS=30*60*1000;
const CHANNELS=new Set(['stable','beta','internal']);
function validateRelease(input,auth){
 assertRoot(auth);
 const channel=input?.channel;
 if(!CHANNELS.has(channel))throw Error('invalid_release_channel');
 const version=input.version;
 if(typeof version!=='string')throw Error('invalid_release_version');
 if(!/^\d{1,3}\.\d{1,3}\.\d{1,4}(?:\+\d{1,6})?$/.test(version))throw Error('invalid_release_version');
 const minBuild=input.minBuild;
 if(!Number.isSafeInteger(minBuild)||minBuild<0||minBuild>99999999)throw Error('invalid_release_build');
 const notes=input.notes??'';
 if(typeof notes!=='string'||notes.length>1000||/[\u0000-\u0008\u000b-\u001f\u007f]/.test(notes))throw Error('invalid_release_notes');
 if(input.maintenance!==undefined&&typeof input.maintenance!=='boolean')throw Error('invalid_release_maintenance');
 return {channel,version,minBuild,notes,maintenance:input.maintenance===true};
}
function validateIntegration(input,auth){
 assertRoot(auth);
 if(typeof input?.service!=='string'||!ID.test(input.service))throw Error('invalid_integration_service');
 if(typeof input.enabled!=='boolean')throw Error('invalid_integration_enabled');
 // Configuration is deliberately restricted to non-secret metadata. Secrets belong in Secret Manager.
 const endpoint=input.endpoint??'';
 if(typeof endpoint!=='string'||endpoint.length>500)throw Error('invalid_integration_endpoint');
 if(endpoint){
  if(!/^https:\/\/[a-z0-9.-]+(?::443)?(?:\/[a-zA-Z0-9/_-]*)?$/i.test(endpoint))throw Error('invalid_integration_endpoint');
  let url;try{url=new URL(endpoint);}catch{throw Error('invalid_integration_endpoint');}
  const host=url.hostname.toLowerCase().replace(/\.$/,'');
  if(isIP(host)||!host.includes('.')||/(?:^|\.)(?:localhost|local|internal|test|invalid|onion|home|lan)$/.test(host)||
    host.split('.').some(label=>! /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(label)))throw Error('invalid_integration_endpoint');
 }
 return {service:input.service,enabled:input.enabled,endpoint};
}
// Optional CAS keeps older clients compatible; new console always sends the observed revision.
function nextConfigRevision(current,expected){
 const revision=current?.revision??0;
 if(!Number.isSafeInteger(revision)||revision<0||revision>=Number.MAX_SAFE_INTEGER)throw Error('invalid_config_revision');
 if(expected!==undefined&&(!Number.isSafeInteger(expected)||expected<0||expected!==revision))throw Error('invalid_config_revision_conflict');
 return revision+1;
}
function validateOperation(input,auth){
 assertRoot(auth);
 const id=input?.operationId;
 if(typeof id!=='string'||!/^(?:[a-f0-9]{32}|[A-Za-z0-9]{20})$/.test(id))throw Error('invalid_operation_id');
 return id;
}
function sanitizeOperation(doc){
 return {id:doc.id,kind:doc.kind,targetUid:doc.targetUid??null,status:doc.status,
   actorUid:doc.actorUid,createdAtMs:doc.createdAtMs,updatedAtMs:doc.updatedAtMs??doc.completedAtMs??doc.failedAtMs??null,
   errorCode:doc.errorCode||null};
}
function validatePage(input){
 const limit=input?.limit===undefined?30:input.limit;
 if(!Number.isSafeInteger(limit))throw Error('invalid_page_limit');
 if(limit<1||limit>100)throw Error('invalid_page_limit');
 const cursor=input?.cursor;
 if(cursor!=null&&(typeof cursor!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(cursor)))throw Error('invalid_page_cursor');
 const status=input?.status;
 if(status!==undefined&&status!==null&&!OP_STATUSES.has(status))throw Error('invalid_operation_status');
 return {limit,cursor:cursor||null,...(status?{status}:{})};
}
function validateCursorRecord(row,status){
 if(!row||!Number.isSafeInteger(row.createdAtMs)||row.createdAtMs<0||(status&&row.status!==status))
  throw Error('invalid_page_cursor');
}
function staleCutoff(nowMs,minutes=STALE_AFTER_MS/60000){
 if(!Number.isSafeInteger(minutes)||minutes<5||minutes>1440)throw Error('invalid_stale_minutes');
 const interval=minutes*60000;
 if(!Number.isSafeInteger(nowMs)||nowMs<interval)throw Error('invalid_server_clock');
 return nowMs-interval;
}
// A settings restore has no targetUid. Never call Auth with an absent UID.
function inspectionPlan(op){
 if(!op||typeof op!=='object')throw Error('invalid_operation_record');
 if(op.kind==='settings_restore'){
  if(typeof op.snapshotId!=='string'||!op.snapshotId)throw Error('invalid_operation_record');
  return {source:'settings',snapshotId:op.snapshotId};
 }
 if(op.kind==='role'){
  if(typeof op.targetUid!=='string'||!op.targetUid||typeof op.requestedRole!=='string')throw Error('invalid_operation_record');
  return {source:'auth',targetUid:op.targetUid,expected:{role:op.requestedRole}};
 }
 if(op.kind==='account'){
  if(typeof op.targetUid!=='string'||!op.targetUid||typeof op.requestedDisabled!=='boolean')throw Error('invalid_operation_record');
  return {source:'auth',targetUid:op.targetUid,expected:{disabled:op.requestedDisabled}};
 }
 throw Error('invalid_operation_kind');
}
function compareInspection(expected,observed,status){
 const matches=Object.keys(expected).every(k=>expected[k]===observed[k]);
 return {matches,requiresReview:!matches||status!=='completed'};
}
module.exports={STALE_AFTER_MS,validateCursorRecord,staleCutoff,nextConfigRevision,validateRelease,validateIntegration,validateOperation,sanitizeOperation,validatePage,inspectionPlan,compareInspection};
