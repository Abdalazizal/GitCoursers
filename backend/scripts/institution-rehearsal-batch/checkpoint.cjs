'use strict';
const {exact}=require('../../functions/institution_readiness/contract.cjs');
function header(report,target,completed=0,status='in_progress'){return {shcaRecoveryBatchRehearsal:true,institutionId:report.institutionId,sourceProject:report.sourceProject,targetProject:target,fingerprint:report.fingerprint,approval:report.approval,totalBatches:report.batches.length,completed,status};}
function parse(row,report,target){const expected=header(report,target,row?.completed,row?.status);if(!exact(row,Object.keys(expected))||!Number.isInteger(row.completed)||row.completed<0||row.completed>report.batches.length||!['in_progress','verified'].includes(row.status)||(row.status==='verified'&&row.completed!==report.batches.length)||Object.keys(expected).some(k=>row[k]!==expected[k]))throw Error('recovery_batch_checkpoint_conflict');return row;}
module.exports={header,parse};
