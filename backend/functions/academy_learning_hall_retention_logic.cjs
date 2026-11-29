'use strict';
const TYPES=new Set(['private_journal','discussion','session_metadata','assistant_usage','caption_track']);
const MIN=1,MAX=3650;
function validatePolicy(input){
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['category','retentionDays','legalHold','deleteAfterExpiry','policyVersion'].includes(k)))throw Error('invalid_retention_policy');
 if(!TYPES.has(input.category)||!Number.isSafeInteger(input.retentionDays)||input.retentionDays<MIN||input.retentionDays>MAX||typeof input.legalHold!=='boolean'||typeof input.deleteAfterExpiry!=='boolean'||!Number.isSafeInteger(input.policyVersion)||input.policyVersion<1||input.policyVersion>100000)throw Error('invalid_retention_policy');
 return input;
}
function decide(record,policy,nowMs){
 validatePolicy(policy);
 if(!record||typeof record!=='object'||!Number.isSafeInteger(nowMs)||nowMs<0||!Number.isSafeInteger(record.updatedAtMs)||record.updatedAtMs<0||record.updatedAtMs>nowMs)return {action:'review',reason:'invalid_record'};
 if(record.category!==policy.category)return {action:'review',reason:'category_mismatch'};
 if(policy.legalHold||record.legalHold===true)return {action:'retain',reason:'legal_hold'};
 if(!policy.deleteAfterExpiry)return {action:'retain',reason:'deletion_disabled'};
 if(nowMs-record.updatedAtMs<policy.retentionDays*86400000)return {action:'retain',reason:'not_expired'};
 return {action:'eligible_for_review',reason:'retention_expired'};
}
module.exports={validatePolicy,decide};
