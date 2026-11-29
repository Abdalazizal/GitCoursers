'use strict';
const Read=require('../policy-history-recovery/read.cjs'),{exact}=require('../institution-rehearsal/target.cjs'),{parse}=require('./checkpoint.cjs');
async function inspect(tx,root,o,p,batches){const snap=await tx.get(root),rows=await Read.inspect(tx,root,o.inst,o.types);if(!snap.exists){if(rows.length)throw Error('policy_batch_target_conflict');return {status:'absent',completed:0,observedRecords:0};}const h=parse(snap.data(),p);if(!exact(rows,batches.slice(0,h.completed).flat()))throw Error('policy_batch_target_conflict');return {status:h.status,completed:h.completed,observedRecords:rows.length};}
module.exports={inspect};
