'use strict';
const DAY=86400000;
// UTC minute of day, null retains the existing elapsed-time cadence.
const valid=v=>v===null||Number.isSafeInteger(v)&&v>=0&&v<1440;
function first(now,minute){if(!valid(minute)||!Number.isSafeInteger(now)||now<0)throw Error('invalid_report_schedule_clock');if(minute===null)return now;const slot=Math.floor(now/DAY)*DAY+minute*60000;return slot>=now?slot:slot+DAY;}
function next(now,interval,minute){if(!valid(minute)||![1,7,30].includes(interval)||!Number.isSafeInteger(now)||now<0)throw Error('invalid_report_schedule_clock');return minute===null?now+interval*DAY:(Math.floor(now/DAY)+interval)*DAY+minute*60000;}
module.exports={DAY,valid,first,next};
