'use strict';
const I=require('./academy_recommendation_saved_items.cjs');
// Absence is deliberately not interpreted as completion: scans can be partial,
// course access may change, and each snapshot has a storage limit.
function compare(before,after){if(before.institutionId!==after.institutionId||before.studentUid!==after.studentUid||before.jobId===after.jobId||before.snapshot.createdAtMs>=after.snapshot.createdAtMs)throw Error('invalid_recommendation_archive_compare');const old=new Map(before.snapshot.items.map(x=>[I.key(x),x])),next=new Map(after.snapshot.items.map(x=>[I.key(x),x]));let matched=0,remainingDelta=0,returnedDelta=0,changed=0;for(const [key,a] of old){const b=next.get(key);if(!b)continue;matched++;remainingDelta+=b.remaining-a.remaining;returnedDelta+=b.returned-a.returned;if(a.remaining!==b.remaining||a.returned!==b.returned)changed++;}return {scope:'matched_observations_not_completion',beforeJobId:before.jobId,afterJobId:after.jobId,matched,onlyBefore:old.size-matched,onlyAfter:next.size-matched,changed,remainingDelta,returnedDelta,beforeOmitted:before.snapshot.omitted,afterOmitted:after.snapshot.omitted};}
module.exports={compare};
