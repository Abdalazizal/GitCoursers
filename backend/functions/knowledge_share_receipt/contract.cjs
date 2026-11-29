'use strict';
const {createHash}=require('node:crypto');
const D=require('../knowledge_shared_draft/contract.cjs'),R=require('../knowledge_share_revision.cjs');
const hex=(value,length)=>typeof value==='string'&&value.length===length&&/^[a-f0-9]+$/.test(value);
function request(data){if(!hex(data.operationId,32)||typeof data.title!=='string'||!data.title.trim())throw Error('invalid');const content=D.content(data);return {operationId:data.operationId,expectedSequence:D.version(data.expectedSequence),expectedRevision:R.revision(data.expectedRevision),...content};}
function digest(input){return createHash('sha256').update(JSON.stringify(input)).digest('hex');}
function stored(row,uid){if(row===undefined)return null;if(!row||row.uid!==uid||row.schema!==1||D.version(row.sequence)<1||!hex(row.operationId,32)||!hex(row.digest,64)||typeof row.unchanged!=='boolean'||typeof row.merged!=='boolean')throw Error('invalid');R.revision(row.resultRevision);return row;}
function publicReceipt(row){return row?{sequence:row.sequence,operationId:row.operationId,resultRevision:row.resultRevision,unchanged:row.unchanged,merged:row.merged}: {sequence:0,operationId:null,resultRevision:null};}
module.exports={request,digest,stored,publicReceipt};
