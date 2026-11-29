'use strict';
const {MAX_BATCH_RECORDS,MAX_BATCH_BYTES}=require('./limits.cjs');
function partition(rows){const batches=[];let current=[],bytes=0;for(const row of rows){const size=Buffer.byteLength(JSON.stringify(row));if(size>MAX_BATCH_BYTES)throw Error('recovery_batch_row_limit');if(current.length&&(current.length>=MAX_BATCH_RECORDS||bytes+size>MAX_BATCH_BYTES)){batches.push(current);current=[];bytes=0;}current.push(row);bytes+=size;}if(current.length)batches.push(current);return batches;}
module.exports={partition};
