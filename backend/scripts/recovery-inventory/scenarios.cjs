'use strict';
const B=require('./budget.cjs');
const M=require('../institution-recovery/manifest.cjs'),C=require('../../functions/institution_readiness/contract.cjs'),P=require('./contract.cjs'),D=require('./directory.cjs'),V=require('./verify.cjs'),R=require('./retention.cjs');
// Scan and authenticate each archive only once, then compare two read-only policies.
function compare({directory,inst,source,types,password,baseline,proposed,clock=Date.now,limits}){
 M.project(source);C.institution(inst);P.policy(baseline.keep,baseline.days);P.policy(proposed.keep,proposed.days);
 const scan=D.scan(directory),{entries,budget}=B.verifyAll(scan.items,{inst,types,password,source},V.verify,limits),now=clock();
 if(!Number.isSafeInteger(now)||now<1)throw Error('recovery_inventory_invalid_clock');
 const a=R.retention(entries,{...baseline,now}),b=R.retention(entries,{...proposed,now});
 const previous=new Map(a.entries.map(x=>[x.name,x.decision]));
 const changes=b.entries.filter(x=>previous.get(x.name)!==x.decision).map(x=>({name:x.name,before:previous.get(x.name),after:x.decision}));
 const summary=r=>({hold:r.hold,verified:r.verified,unverified:r.unverified,distinctFingerprints:r.distinctFingerprints,reviewCandidates:r.reviewCandidates,future:r.future});
 return {scope:'academic_retention_policy_comparison_read_only',institutionId:inst,sourceProject:source,observedAtMs:now,dateBasis:'unauthenticated_filename_utc_day',ignoredCount:scan.ignoredCount,budget,baseline:{policy:baseline,...summary(a)},proposed:{policy:proposed,...summary(b)},changes,deleted:0};
}
module.exports={compare};
