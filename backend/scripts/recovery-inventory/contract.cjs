'use strict';
const RE=/^academic-(\d{4}-\d{2}-\d{2})-([a-f0-9]{64})\.shcaenc$/;
const DAY=86400000,MAX_ENTRIES=500;
function parse(name){const m=RE.exec(name);if(!m)return null;const d=new Date(m[1]+'T00:00:00Z');if(!Number.isFinite(d.getTime())||d.toISOString().slice(0,10)!==m[1])return null;return {name,day:m[1],fingerprint:m[2],time:d.getTime()};}
function policy(keep,days){if(!Number.isSafeInteger(keep)||keep<2||keep>100||!Number.isSafeInteger(days)||days<1||days>3650)throw Error('recovery_inventory_invalid_policy');return {keep,days};}
module.exports={parse,policy,DAY,MAX_ENTRIES};
