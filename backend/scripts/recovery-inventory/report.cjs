'use strict';
const IO=require('../workspace-archive-io.cjs'),{inventory}=require('./index.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
const MAX_REPORT=1024*1024;
function writeReport(options,file){const report=inventory(options),raw=JSON.stringify(report,null,2);if(Buffer.byteLength(raw)>MAX_REPORT)throw Error('recovery_inventory_report_limit');IO.writeNew(file,raw);const check=JSON.parse(IO.read(file,MAX_REPORT));if(digest(check)!==digest(report))throw Error('recovery_inventory_report_mismatch');return {status:'local_report_written',verified:report.verified,unverified:report.unverified,reviewCandidates:report.reviewCandidates,budget:report.budget,hold:report.hold,deleted:0};}
module.exports={writeReport,MAX_REPORT};
