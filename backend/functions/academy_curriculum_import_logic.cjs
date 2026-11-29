'use strict';
/** Institutional curriculum import: server-side normalization, no publication, and no replacement. */
const crypto=require('node:crypto');
const Workflow=require('./academy_workflow_logic.cjs');
const Specialized=require('./academy_curriculum_import_specialized.cjs');
const MAX_RECORDS=12, MAX_REQUEST_BYTES=180000, MAX_RECORD_BYTES=55000;
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const safeId=v=>typeof v==='string'&&ID.test(v)&&!/^__.*__$/.test(v);
const SUPPORTED=new Set(['field','department','discipline','track','program','course','lesson',...Specialized.TYPES]);
const RANK={field:0,department:1,discipline:1,track:2,program:3,course:4,lesson:5,unit:6,week:7,skill:8,prerequisite:9};
function canonical(value){
  if(Array.isArray(value))return value.map(canonical);
  if(value&&typeof value==='object')return Object.fromEntries(Object.keys(value)
    .filter(k=>value[k]!==undefined).sort().map(k=>[k,canonical(value[k])]));
  return value;
}
function digest(value){return crypto.createHash('sha256')
  .update(JSON.stringify(canonical(value))).digest('hex');}
function batchKey(institutionId,ownerUid,batchId){
  if(!safeId(batchId)||!safeId(ownerUid)||
    !safeId(institutionId)||! /^[A-Za-z0-9_-]{3,80}$/.test(institutionId))throw Error('curriculum_import_invalid_identity');
  return digest({institutionId,ownerUid,batchId});
}
function records(input,institutionId){
  if(!Array.isArray(input)||!input.length||input.length>MAX_RECORDS||
      Buffer.byteLength(JSON.stringify(input))>MAX_REQUEST_BYTES)
    throw Error('curriculum_import_size_limit');
  const ids=new Set();
  const normalized=input.map((entry,index)=>{
    if(!entry||typeof entry!=='object'||Array.isArray(entry)||
        !SUPPORTED.has(entry.type)||!safeId(entry.recordId)||
        ids.has(entry.recordId)||
        Buffer.byteLength(JSON.stringify(entry))>MAX_RECORD_BYTES)
      throw Error('curriculum_import_invalid_record_'+index);
    ids.add(entry.recordId);
    // Every submitted row is normalized by the SAME server validator as
    // ordinary catalog drafting. Untrusted status, owner, revision, etc. are
    // never forwarded to the catalog. No automatic approvals are possible.
    const clean=Specialized.TYPES.has(entry.type)?Specialized.normalize(Object.fromEntries(Object.entries(entry).filter(([k])=>k!=='institutionId'))):
      Workflow.validatePayload({...entry,institutionId,status:'draft'});
    if((!Specialized.TYPES.has(entry.type)&&clean.institutionId!==institutionId)||
       !SUPPORTED.has(clean.type))
      throw Error('curriculum_import_invalid_record_'+index);
    return Specialized.TYPES.has(entry.type)?{...clean,institutionId}:clean;
  });
  // A parent created in this batch is not yet PUBLISHED. Pause rather than
  // manufacturing a parent approval during the import. Sort simply helps the
  // operator process ancestors first; acceptance still requires live approval.
  normalized.sort((a,b)=>RANK[a.type]-RANK[b.type]||a.recordId.localeCompare(b.recordId));
  return normalized;
}
function seal(row){const {createdAt,updatedAt,...safe}=row;return digest(safe);}
function validateStored(row,identity){
  if(!row||row.recordId!==identity||!ID.test(row.institutionId)||
    !ID.test(row.ownerUid)||!ID.test(row.batchId)||
    row.recordId!==batchKey(row.institutionId,row.ownerUid,row.batchId)||
    !['staged','submitted','approved','rejected','applying','completed','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.cursor)||row.cursor<0||
    !Number.isSafeInteger(row.expiresAt)||row.expiresAt<1||
    !Array.isArray(row.records)||row.records.length<1||row.records.length>MAX_RECORDS||
    row.cursor>row.records.length||
    (row.status==='completed'&&row.cursor!==row.records.length)||
    row.recordsDigest!==digest(row.records))throw Error('curriculum_import_integrity_failed');
  // Server-stored data is re-validated before any mutation.
  if(JSON.stringify(records(row.records,row.institutionId))!==JSON.stringify(row.records))
    throw Error('curriculum_import_integrity_failed');
  return row;
}
function publicRow(row){return {batchId:row.batchId,revision:row.revision,
  status:row.status,processed:row.cursor,total:row.records.length,
  nextId:row.records[row.cursor]?.recordId||null,
  importedTypes:[...new Set(row.records.map(r=>r.type))],
  reviewedBy:row.reviewerUid||null,expiresAt:row.expiresAt,
  sourceLabel:row.sourceLabel,scope:'staged_reviewed_import_creates_drafts_only'};}
module.exports={MAX_RECORDS,MAX_REQUEST_BYTES,ID,SUPPORTED,RANK,canonical,
  digest,batchKey,records,seal,validateStored,publicRow};
