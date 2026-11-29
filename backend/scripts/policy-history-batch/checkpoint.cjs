'use strict';
const {exact}=require('../../functions/institution_readiness/contract.cjs');
function header(p,completed=0,status='in_progress'){return {kind:'shca_policy_history_batch_v1',institutionId:p.institutionId,sourceProject:p.sourceProject,targetProject:p.targetProject,fingerprint:p.fingerprint,approval:p.approval,records:p.records,totalBatches:p.batches.length,completed,status};}
function parse(row,p){if(!row||!Number.isSafeInteger(row.completed)||row.completed<0||row.completed>p.batches.length||!['verified','in_progress'].includes(row.status)||row.status==='verified'&&row.completed!==p.batches.length)throw Error('policy_batch_checkpoint_conflict');const expected=header(p,row.completed,row.status);if(!exact(row,Object.keys(expected))||Object.keys(expected).some(k=>row[k]!==expected[k]))throw Error('policy_batch_checkpoint_conflict');return row;}
module.exports={header,parse};
