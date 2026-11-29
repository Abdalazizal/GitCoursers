'use strict';
const DAY=86400000;
const MAX_DAYS=30;
function expiry(input, now=Date.now()){
 if(!Object.hasOwn(input,'editDays'))return undefined;
 const days=input.editDays;
 if(days===null)return null;
 if(input.role!=='edit'||!Number.isInteger(days)||days<1||days>MAX_DAYS||!Number.isSafeInteger(now)||now<1||!Number.isSafeInteger(now+days*DAY))throw Error('invalid');
 return now+days*DAY;
}
function recipientCanEdit(row,now=Date.now()){
 if(row.role!=='edit')return false;
 const end=row.editExpiresAtMs;
 return end===undefined||end===null||Number.isSafeInteger(end)&&end>now;
}
function applyWindow(row,input,now=Date.now()){
 const end=expiry(input,now);
 // A read-only grant cannot retain an expired editing lease. Old unrestricted
 // grants remain compatible; changing role requires an explicit owner action.
 if(input.role==='read'){
  if(end!==undefined&&end!==null)throw Error('invalid');
  return Object.hasOwn(row,'editExpiresAtMs')||end!==undefined?{...row,editExpiresAtMs:null}:row;
 }
 return end===undefined?row:{...row,editExpiresAtMs:end};
}
module.exports={DAY,MAX_DAYS,expiry,recipientCanEdit,applyWindow};
