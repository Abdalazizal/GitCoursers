'use strict';
const {DAY}=require('./contract.cjs');
// Filename dates are operational hints only, not authenticated backup timestamps.
function coverage(entries,now){const days=[...new Set(entries.filter(r=>r.status==='verified'&&r.time<=now).map(r=>r.day))].sort();const newest=days.at(-1)||null,oldest=days[0]||null;return {verifiedDays:days.length,newestNamedDay:newest,oldestNamedDay:oldest,daysSinceNewestNamedDay:newest===null?null:Math.floor((now-Date.parse(newest+'T00:00:00Z'))/DAY),dateBasis:'unauthenticated_filename_utc_day'};}
module.exports={coverage};
