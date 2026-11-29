'use strict';
const {inspect}=require('./inspect.cjs'),{exact}=require('../institution-rehearsal/target.cjs'),{parse}=require('./checkpoint.cjs');
async function verify(tx,root,report,batches,inst,types,target){const snap=await tx.get(root);const found=await inspect(tx,root,inst,types);if(!snap.exists){if(found.length)throw Error('recovery_batch_orphan_rows');return {completed:0,status:'absent',observedRecords:0};}const checkpoint=parse(snap.data(),report,target);const expected=batches.slice(0,checkpoint.completed).flat();if(!exact(found,expected))throw Error('recovery_batch_target_conflict');return {...checkpoint,observedRecords:found.length};}
module.exports={verify};
