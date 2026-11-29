'use strict';
const {DAY,policy}=require('./contract.cjs');
function retention(entries,{keep,days,now}){policy(keep,days);if(!Number.isFinite(now))throw Error('recovery_inventory_invalid_clock');const sorted=entries.filter(e=>e.status==='verified').sort((a,b)=>b.time-a.time||a.name.localeCompare(b.name));const invalid=entries.filter(e=>e.status!=='verified'),future=sorted.filter(e=>e.time>now),hold=invalid.length>0||future.length>0||new Set(sorted.map(r=>r.fingerprint)).size<keep;
 const protectedFingerprints=new Set();for(const row of sorted){if(protectedFingerprints.size>=keep)break;protectedFingerprints.add(row.fingerprint);}
 // Protect at least the newest file per distinct fingerprint, and every recent file.
 const selected=new Set();const results=sorted.map(row=>{let reason;if(hold)reason='inventory_hold';else if(row.time>=now-days*DAY)reason='recent';else if(protectedFingerprints.has(row.fingerprint)&&!selected.has(row.fingerprint))reason='minimum_distinct_snapshots';else reason='review_candidate';selected.add(row.fingerprint);return {...row,decision:reason};});
 return {hold,verified:sorted.length,distinctFingerprints:new Set(sorted.map(r=>r.fingerprint)).size,unverified:invalid.length,future:future.length,reviewCandidates:results.filter(r=>r.decision==='review_candidate').length,entries:[...results,...invalid.map(r=>({...r,decision:'hold_unverified'}))],deleted:0,dateBasis:'unauthenticated_filename_utc_day'};
}
module.exports={retention};
