'use strict';
const IO=require('../workspace-archive-io.cjs'),P=require('./plan.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
const MAX_BYTES=128*1024;
// A current read-only inspection of both locations, not a signed receipt or
// a proof of separate physical media. The output never includes archive data.
function writeReport(options,file){const report=P.preview(options),raw=JSON.stringify(report,null,2);if(Buffer.byteLength(raw)>MAX_BYTES)throw Error('recovery_replica_report_limit');IO.writeNew(file,raw);const check=JSON.parse(IO.read(file,MAX_BYTES));if(digest(check)!==digest(report))throw Error('recovery_replica_report_mismatch');return {status:'replica_report_written',entries:report.entries.length,identical:report.entries.filter(e=>e.state==='identical').length,missing:report.entries.filter(e=>e.state==='missing').length,approval:report.approval,deleted:0};}
module.exports={writeReport,MAX_BYTES};
