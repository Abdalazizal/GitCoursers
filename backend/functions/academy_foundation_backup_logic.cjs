'use strict';
const {createHash}=require('node:crypto');
const P=require('./academy_foundation_policy.cjs');
const G=require('./academy_foundation_governance_policy.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const ALLOWED=['registrationEnabled','maintenanceMode','supportEmail','privacyPolicyVersion'];
function normalizeSettings(input){
 if(!input||typeof input!=='object'||Array.isArray(input))throw Error('invalid_backup_settings');
 const out={};for(const key of ALLOWED){if(Object.hasOwn(input,key)){
  const v=input[key];if(typeof v!==(key==='registrationEnabled'||key==='maintenanceMode'?'boolean':'string') ||
   (typeof v==='string'&&(v.length>160||/[\u0000-\u001f]/.test(v))))throw Error('invalid_backup_settings');out[key]=v;
 }}return out;
}
function canonical(settings){return JSON.stringify(Object.fromEntries(Object.entries(normalizeSettings(settings)).sort(([a],[b])=>a.localeCompare(b))));}
function checksum(settings){return createHash('sha256').update(canonical(settings)).digest('hex');}
function validateRestore(input,auth){assertRoot(auth);
 if(!input||input.confirm!=='RESTORE_FOUNDATION_SETTINGS'||typeof input.snapshotId!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(input.snapshotId)||
 typeof input.expectedSha256!=='string'||!/^[a-f0-9]{64}$/.test(input.expectedSha256))throw Error('invalid_backup_restore_request');
 if(input.expectedCurrentSha256!==undefined&&(typeof input.expectedCurrentSha256!=='string'||! /^[a-f0-9]{64}$/.test(input.expectedCurrentSha256)))throw Error('invalid_backup_restore_request');
 return {snapshotId:input.snapshotId,expectedSha256:input.expectedSha256,...(input.expectedCurrentSha256!==undefined?{expectedCurrentSha256:input.expectedCurrentSha256}:{})};
}
// Version 1 keeps the original checksum. Version 2 covers both settings and
// policy, including its revision, so concurrent edits invalidate a preview.
function snapshotHash(settings,policy,governance){
 if(governance!==undefined)return createHash('sha256').update(JSON.stringify({schemaVersion:3,settings:JSON.parse(canonical(settings)),policy:P.validatePolicy(policy),governance:G.validate(governance)})).digest('hex');
 if(policy===undefined)return checksum(settings);
 return createHash('sha256').update(JSON.stringify({schemaVersion:2,settings:JSON.parse(canonical(settings)),policy:P.validatePolicy(policy)})).digest('hex');
}
function decodeBackup(row){
 if(!row||row.status!=='available'||![1,2,3].includes(row.schemaVersion??1))throw Error('invalid_snapshot_id');
 const settings=normalizeSettings(row.settings);
 const policy=[2,3].includes(row.schemaVersion)?P.validatePolicy(row.policy):undefined;
 const governance=row.schemaVersion===3?G.validate(row.governance):undefined;
 if(snapshotHash(settings,policy,governance)!==row.sha256)throw Error('foundation_backup_integrity_failure');
 return {settings,policy,...(governance?{governance}:{})};
}
function previewChanges(saved,current){
 const changes=ALLOWED.filter(k=>Object.hasOwn(saved.settings,k)&&saved.settings[k]!==current.settings[k]).map(k=>({key:k,current:current.settings[k]??null,restored:saved.settings[k]}));
 if(saved.policy)for(const k of Object.keys(P.DEFAULT))if(k!=='revision'&&saved.policy[k]!==current.policy[k])changes.push({key:`policy.${k}`,current:current.policy[k],restored:saved.policy[k]});
 if(saved.governance)for(const k of Object.keys(G.DEFAULT))if(k!=='revision'&&saved.governance[k]!==current.governance[k])changes.push({key:`governance.${k}`,current:current.governance[k],restored:saved.governance[k]});
 if(saved.governance){for(const k of G.OPTIONAL){const fallback=k==='riskMatrix'?G.DEFAULT_MATRIX:null;const before=current.governance[k]??fallback,after=saved.governance[k]??fallback;if(JSON.stringify(before)!==JSON.stringify(after))changes.push({key:`governance.${k}`,current:before,restored:after});}}
 return changes;
}
module.exports={snapshotHash,decodeBackup,previewChanges,ALLOWED,normalizeSettings,canonical,checksum,validateRestore};
