'use strict';
const path=require('node:path'),IO=require('../workspace-archive-io.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
function save(directory,report){require('./report-contract.cjs').validate(report,report.institutionId,report.sourceProject);const file=path.join(directory,`cycle-${report.runId}.json`),raw=JSON.stringify(report,null,2);IO.writeNew(file,raw);if(IO.read(file,65536)!==raw)throw Error('recovery_cycle_report_verify');return {file:path.basename(file),reportSha256:digest(report)};}
function metrics(r){return {verified:r.verified,unverified:r.unverified,distinctFingerprints:r.distinctFingerprints,reviewCandidates:r.reviewCandidates,hold:r.hold,verifiedDays:r.coverage.verifiedDays,newestNamedDay:r.coverage.newestNamedDay};}
module.exports={save,metrics};
