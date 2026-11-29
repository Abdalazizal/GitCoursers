'use strict';
// Deterministic, bounded playback checkpoint validation and conflict resolution.
const ID=/^[A-Za-z0-9_-]{1,128}$/;
const HASH=/^[a-f0-9]{64}$/;
function checkpoint(value){
 if(!value||typeof value!=='object'||Array.isArray(value))throw Error('invalid_checkpoint');
 const keys=['studentId','lessonId','assetSha256','positionMs','durationMs','updatedAtMs','revision','completed'];
 if(Object.keys(value).some(k=>!keys.includes(k))||!ID.test(value.studentId||'')||!ID.test(value.lessonId||'')||!HASH.test(value.assetSha256||'')||!Number.isSafeInteger(value.durationMs)||value.durationMs<=0||value.durationMs>86400000||!Number.isSafeInteger(value.positionMs)||value.positionMs<0||value.positionMs>value.durationMs||!Number.isSafeInteger(value.updatedAtMs)||value.updatedAtMs<0||!Number.isSafeInteger(value.revision)||value.revision<0||typeof value.completed!=='boolean')throw Error('invalid_checkpoint');
 return {...value};
}
function mergeCheckpoint(stored,incoming,{authenticatedStudentId,expectedAssetSha256,serverNowMs}={}){
 const next=checkpoint(incoming);
 if(!ID.test(authenticatedStudentId||'')||next.studentId!==authenticatedStudentId)throw Error('checkpoint_forbidden');
 if(!HASH.test(expectedAssetSha256||'')||next.assetSha256!==expectedAssetSha256)throw Error('asset_mismatch');
 if(!Number.isSafeInteger(serverNowMs)||serverNowMs<0)throw Error('invalid_server_clock');
 if(next.updatedAtMs>serverNowMs+300000)throw Error('future_checkpoint');
 if(stored==null)return {...next,revision:1,updatedAtMs:serverNowMs};
 const old=checkpoint(stored);
 if(old.studentId!==next.studentId||old.lessonId!==next.lessonId||old.assetSha256!==next.assetSha256||old.durationMs!==next.durationMs)throw Error('checkpoint_identity_mismatch');
 if(next.revision!==old.revision)return { ...old,conflict:true };
 return {...next,revision:old.revision+1,updatedAtMs:serverNowMs,completed:old.completed||next.completed};
}
module.exports={checkpoint,mergeCheckpoint};
