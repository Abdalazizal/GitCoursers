'use strict';
/** Canonical institutional learning evidence. These rows must originate in a
 * reviewed administrative export, not a client's progress or quiz responses. */
const {createHash} = require('node:crypto');
const ID = /^[A-Za-z0-9_-]{1,120}$/;
const INSTITUTION = /^[A-Za-z0-9_-]{3,80}$/;
const SOURCE = /^[A-Za-z0-9_.-]{3,64}$/;
const SOURCE_ID = /^[A-Za-z0-9_.-]{1,128}$/;
const MIN_STUDENTS = 5;
function recordOfEvidence(record) {
  if (record === null || typeof record !== 'object' || Array.isArray(record) ||
      !['assessment','achievement'].includes(record.kind) ||
      !ID.test(record.disciplineId || '') ||
      !SOURCE.test(record.sourceSystem || '') ||
      !SOURCE_ID.test(record.sourceRecordId || '')) {
    throw new TypeError('Invalid official academic evidence');
  }
  const common = {kind:record.kind, disciplineId:record.disciplineId,
    sourceSystem:record.sourceSystem,sourceRecordId:record.sourceRecordId};
  if(record.kind === 'assessment') {
    if (Object.keys(record).some(k=>![...Object.keys(common),'percent','result'].includes(k)) ||
        typeof record.percent !== 'number' || !Number.isFinite(record.percent) ||
        record.percent < 0 || record.percent > 100 ||
        !['passed','failed'].includes(record.result)) {
      throw new TypeError('Only official verified scored assessments are allowed');
    }
    return {...common, percent:record.percent, result:record.result};
  }
  if (Object.keys(record).some(k=>![...Object.keys(common),'status','completedAt'].includes(k)) ||
      record.status !== 'completed' || typeof record.completedAt !== 'string' ||
      !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,3})?Z$/.test(record.completedAt) ||
      !Number.isFinite(Date.parse(record.completedAt)) ||
      new Date(record.completedAt).toISOString().slice(0,19) !== record.completedAt.slice(0,19)) {
    throw new TypeError('Only completed official achievements with an event timestamp are allowed');
  }
  return {...common,status:'completed',completedAt:record.completedAt};
}
function evidenceId({institutionId,uid,record}) {
  const fields=recordOfEvidence(record);
  const unique=[institutionId,uid,fields.kind,fields.sourceSystem,fields.sourceRecordId];
  return 'e_'+createHash('sha256').update(JSON.stringify(unique)).digest('hex').slice(0,40);
}
function assertAnalyticsActor(auth,institutionId) {
  if(!INSTITUTION.test(institutionId || '') ||
      !auth?.uid || auth.token?.email_verified !== true ||
      auth.token?.institutionId !== institutionId || auth.token?.role !== 'admin') {
    throw new Error('permission_denied');
  }
  return auth.uid;
}
/** Independently cross-check indexed evidence against the atomic import audit
 * receipt. The record path is deterministic so a second import cannot inflate
 * scores by assigning another document ID to the same official source. */
function assertEvidenceProvenance({institutionId,documentId,row,receipt}) {
  const receiptId=row?.auditReceiptId;
  if(row?.sourceSystem==='academy_internal' ||
      typeof receiptId!=='string' || !/^imp_[a-f0-9]{64}$/.test(receiptId) ||
      !receipt || receipt.status!=='committed' ||
      receipt.sha256!==receiptId.slice(4) ||
      receipt.collection!=='verified_academy_evidence' ||
      receipt.institutionId!==institutionId ||
      receipt.uid!==row.studentUid ||
      !Number.isSafeInteger(receipt.recordCount) || receipt.recordCount<1 ||
      receipt.recordCount>200 ||
      !/^SHCA-[A-Za-z0-9-]{8,80}$/.test(receipt.changeTicket || '')) {
    throw new Error('Untrusted academic evidence receipt');
  }
  const canonical=recordOfEvidence(Object.fromEntries(
    ['kind','disciplineId','sourceSystem','sourceRecordId','percent',
      'result','status','completedAt']
      .filter(k=>Object.hasOwn(row,k)).map(k=>[k,row[k]])));
  const expected=`${row.studentUid}_${evidenceId({institutionId,uid:row.studentUid,record:canonical})}`;
  if(documentId!==expected) throw new Error('Academic evidence identity mismatch');
  return true;
}
/** Never aggregate locally supplied data or unlinked/invalid official rows.
 * Small cohorts have their metrics suppressed. No student identity is returned. */
function buildVerifiedAcademyReport({institutionId,catalog,evidence}) {
  if (!Array.isArray(catalog) || !Array.isArray(evidence) ||
      !INSTITUTION.test(institutionId || '')) throw new TypeError('Invalid verified source input');
  const rows = new Map();
  for(const raw of catalog) {
    if (!ID.test(raw.recordId || '') || !['field','department','discipline','track'].includes(raw.type))
      throw new Error('Invalid institutional catalog');
    if (rows.has(raw.recordId)) throw new Error('Duplicate institutional catalog');
    rows.set(raw.recordId,raw);
  }
  const active = [...rows.values()].filter(r=>r.status==='published');
  const fields = active.filter(r=>r.type==='field');
  const specs = active.filter(r=>r.type==='discipline');
  const groups=new Map(active.map(r=>[r.recordId,{row:r,students:new Set(),
    assessments:0,passedAssessments:0,achievements:0,scoreTotal:0}]));
  const seen=new Set();
  for(const item of evidence) {
    if (item.institutionId !== institutionId) throw new Error('Cross-institution evidence');
    if (!/^[A-Za-z0-9_-]{1,128}$/.test(item.studentUid || ''))
      throw new Error('Invalid student reference');
    const valid=recordOfEvidence(Object.fromEntries(
      ['kind','disciplineId','sourceSystem','sourceRecordId','percent','result','status','completedAt']
        .filter(k=>Object.hasOwn(item,k)).map(k=>[k,item[k]])));
    const identity=evidenceId({institutionId,uid:item.studentUid,record:valid});
    if (!seen.add(identity)) throw new Error('Duplicate academic evidence');
    const discipline=groups.get(valid.disciplineId);
    if (!discipline || discipline.row.type!=='discipline') throw new Error('unmapped evidence');
    const field=groups.get(discipline.row.parentId);
    if (!field || field.row.type!=='field') throw new Error('unmapped evidence');
    if (item.fieldId !== discipline.row.parentId) {
      throw new Error('unmapped evidence: catalog parent changed');
    }
    for(const group of [discipline,field]) {
      group.students.add(item.studentUid);
      if(valid.kind === 'assessment') {
        group.assessments++;
        group.passedAssessments+=valid.result==='passed' ? 1:0;
        group.scoreTotal+=valid.percent;
      } else group.achievements++;
    }
  }
  function exportGroup({row,students,assessments,passedAssessments,achievements,scoreTotal}) {
    const count=students.size;
    const status=count===0?'unavailable':count<MIN_STUDENTS?'suppressed':'available';
    return {id:row.recordId,title:row.title || row.recordId,
      ...(row.type==='discipline'?{fieldId:row.parentId}:{}), status,
      metrics:status==='available'?{students:count,assessments,passedAssessments,
        achievements,averageScore:assessments?
          Math.round(scoreTotal/assessments*100)/100:null}:null};
  }
  return {schemaVersion:2,scope:'institution',source:'institutional_approved_evidence',
    institutionId,status:evidence.length?'available':'unavailable',
    suppressionMinimum:MIN_STUDENTS,
    fields:fields.map(r=>exportGroup(groups.get(r.recordId))),
    specializations:specs.map(r=>exportGroup(groups.get(r.recordId)))};
}
module.exports={recordOfEvidence,evidenceId,assertAnalyticsActor,
  assertEvidenceProvenance,buildVerifiedAcademyReport,MIN_STUDENTS};
