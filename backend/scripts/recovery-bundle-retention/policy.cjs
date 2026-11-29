'use strict';
const C=require('../../functions/institution_readiness/contract.cjs');
function parse(raw){if(!C.exact(raw,['minDistinct','minRuns','minDays'])||!Number.isInteger(raw.minDistinct)||raw.minDistinct<2||raw.minDistinct>20||!Number.isInteger(raw.minRuns)||raw.minRuns<raw.minDistinct||raw.minRuns>20||!Number.isInteger(raw.minDays)||raw.minDays<1||raw.minDays>3650)throw Error('recovery_bundle_retention_invalid_policy');return raw;}
function select(rows,raw,now){const policy=parse(raw);if(!Number.isSafeInteger(now)||now<0)throw Error('recovery_bundle_retention_clock');const ordered=[...rows].sort((a,b)=>b.finishedAt.localeCompare(a.finishedAt)||a.runId.localeCompare(b.runId)),distinct=new Set(ordered.map(r=>r.fingerprint));
 if(ordered.some(r=>Date.parse(r.finishedAt)>now)||distinct.size<policy.minDistinct||ordered.length<policy.minRuns)return {hold:true,distinct:distinct.size,rows:ordered.map(r=>({...r,decision:'hold'}))};
 const protectedIds=new Set(),protectedFingerprints=new Set();for(const row of ordered){if(protectedFingerprints.size>=policy.minDistinct)break;if(!protectedFingerprints.has(row.fingerprint)){protectedFingerprints.add(row.fingerprint);protectedIds.add(row.runId);}}
 return {hold:false,distinct:distinct.size,rows:ordered.map((r,i)=>({...r,decision:i<policy.minRuns?'keep_latest':protectedIds.has(r.runId)?'keep_distinct':now-Date.parse(r.finishedAt)<policy.minDays*86400000?'keep_recent':'review_candidate'}))};
}
module.exports={parse,select};
