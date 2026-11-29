'use strict';
/** Student-owned, privately uploaded formative performance evidence. */
const crypto=require('node:crypto');
const G=require('./academy_competencies_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const TYPES=Object.freeze({'application/pdf':['pdf'],'image/png':['png'],
  'image/jpeg':['jpg','jpeg']});
const MAX_BYTES=6*1024*1024;
const EVIDENCE=/^ev_[A-Za-z0-9_-]{22}$/;
const HASH=/^[0-9a-f]{64}$/;
const STATES=new Set(['reserved','uploaded','submitted','approved','rejected',
  'delete_pending','cancelled','quarantine_hold']);
function details(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    !EVIDENCE.test(input.evidenceId||'')||
    typeof input.filename!=='string'||input.filename.length>100||
    !/^[^\x00-\x1f\\/]+\.[a-zA-Z0-9]{2,5}$/.test(input.filename)||
    input.filename.includes('..')||!Object.hasOwn(TYPES,input.mimeType)||
    !TYPES[input.mimeType].includes(input.filename.split('.').at(-1).toLowerCase())||
    !Number.isSafeInteger(input.sizeBytes)||input.sizeBytes<12||input.sizeBytes>MAX_BYTES||
    !HASH.test(input.sha256||'')||typeof input.description!=='string'||
    input.description.trim().length<12||input.description.length>800||
    /[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(input.description))
    throw Error('invalid_competency_evidence_payload');
  return {recordId:input.evidenceId,filename:input.filename.trim(),mimeType:input.mimeType,
    sizeBytes:input.sizeBytes,sha256:input.sha256,description:input.description.trim()};
}
function quotaKey(courseId,competencyId,cohortId,criterionId,studentUid){
  for(const v of [courseId,competencyId,cohortId,criterionId,studentUid])G.id(v);
  return 'eq_'+crypto.createHash('sha256').update(JSON.stringify(
    [courseId,competencyId,cohortId,criterionId,studentUid])).digest('hex').slice(0,48);
}
function path(row){
  if(!row||!L.INST.test(row.institutionId||'')||!EVIDENCE.test(row.recordId||''))
    throw Error('invalid_competency_evidence_path');
  return `academy_competency_evidence/${row.institutionId}/${row.recordId}`;
}
function expect(row,id,inst,course,skill,cohort){
  if(!row||!EVIDENCE.test(id)||row.recordId!==id||row.institutionId!==inst||
    row.courseId!==course||row.competencyId!==skill||row.cohortId!==cohort||
    !L.UID.test(row.studentUid||'')||!G.id(row.criterionId)||
    !STATES.has(row.status)||!Number.isSafeInteger(row.revision)||row.revision<1||
    !Object.hasOwn(TYPES,row.mimeType)||!HASH.test(row.sha256||'')||
    !Number.isSafeInteger(row.sizeBytes)||row.sizeBytes<12||row.sizeBytes>MAX_BYTES)
    throw Error('competency_evidence_integrity_failed');
  return row;
}
function digest(row){const {createdAt,updatedAt,...body}=row;return G.digest(body);}
function publicRow(row){return {evidenceId:row.recordId,criterionId:row.criterionId,
  studentUid:row.studentUid,cohortId:row.cohortId,filename:row.filename,
  mimeType:row.mimeType,sizeBytes:row.sizeBytes,sha256:row.sha256,
  description:row.description,legalHold:row.legalHold===true,
  reviewedAtUtc:row.reviewedAtUtc||null,
  status:row.status,revision:row.revision,reviewReason:row.reviewReason||'',
  cancelRequestedAtUtc:row.cancelRequestedAtUtc||null,
  scope:'private_formative_performance_file_review_not_official_grade'};}
const csvSafe=require('./safe_csv.cjs').cell;
function csv(rows){return '\ufeff'+[['الشعبة','الطالب','المعيار','الملف','الحالة','المراجعة'],
  ...rows.map(r=>[r.cohortId,r.studentUid,r.criterionId,r.filename,r.status,r.revision])]
  .map(r=>r.map(csvSafe).join(',')).join('\r\n');}
function headType(head,tail){
  if(head.subarray(0,5).toString('latin1')==='%PDF-'&&
    tail.toString('latin1').includes('%%EOF'))return 'application/pdf';
  if(head.subarray(0,8).equals(Buffer.from([137,80,78,71,13,10,26,10]))&&
    head.subarray(12,16).toString()==='IHDR')return 'image/png';
  if(head[0]===255&&head[1]===216&&head[2]===255&&
    tail.at(-2)===255&&tail.at(-1)===217)return 'image/jpeg';
  return null;
}
async function streamVerify(file,row,metadata){
  if(metadata?.contentType!==row.mimeType||Number(metadata.size)!==row.sizeBytes||
    metadata.metadata?.ownerUid!==row.studentUid||metadata.metadata?.sha256!==row.sha256)
    throw Error('competency_evidence_integrity_failed');
  const hasher=crypto.createHash('sha256');let count=0,head=Buffer.alloc(0),tail=Buffer.alloc(0);
  for await(const chunk of file.createReadStream()){
    count+=chunk.length;if(count>MAX_BYTES||count>row.sizeBytes)
      throw Error('competency_evidence_oversize');
    hasher.update(chunk);
    if(head.length<32)head=Buffer.concat([head,chunk]).subarray(0,32);
    tail=Buffer.concat([tail,chunk]).subarray(-1024);
  }
  if(count!==row.sizeBytes||hasher.digest('hex')!==row.sha256||
    headType(head,tail)!==row.mimeType)throw Error('competency_evidence_integrity_failed');
}
async function clearTokens(file,metadata){
  const keys=Object.keys(metadata.metadata||{}).filter(k=>
    k.toLowerCase()==='firebasestoragedownloadtokens'&&metadata.metadata[k]);
  if(keys.length){
    await file.setMetadata({metadata:{...metadata.metadata,
      ...Object.fromEntries(keys.map(k=>[k,null]))}});
    const [current]=await file.getMetadata();
    if(keys.some(k=>current.metadata?.[k]))throw Error('competency_evidence_token_cleanup_failed');
  }
}
module.exports={details,quotaKey,path,expect,digest,publicRow,csv,headType,streamVerify,clearTokens,
  MAX_BYTES,EVIDENCE,HASH};
