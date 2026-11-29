'use strict';
/**
 * Boundary between official school records and Firestore's server-only
 * verified_* collections. No client, AI suggestion or locally entered metric
 * is accepted as a verified record. The caller must separately prove that the
 * input originated from the school's trusted administrative export.
 */
const crypto = require('node:crypto');
const {recordOfEvidence,evidenceId} = require('./academy_verified_evidence.cjs');
const SOURCES = Object.freeze({
  verified_tasks: 'tasks',
  verified_assessments: 'assessments',
  verified_enrollments: 'enrollments',
  verified_academy_evidence: 'academy_evidence',
});
const UID = /^[A-Za-z0-9_-]{1,128}$/;
const DOC_ID = /^[A-Za-z0-9_-]{1,110}$/;
const INSTITUTION = /^[A-Za-z0-9_-]{3,80}$/;
function plainObject(value) {
  return value !== null && typeof value === 'object' &&
    !Array.isArray(value) && Object.getPrototypeOf(value) === Object.prototype;
}
function keys(value, allowed) {
  if (!plainObject(value) || Object.keys(value).some(k => !allowed.includes(k))) {
    throw new TypeError('Unrecognized or malformed trusted import field');
  }
}
function recordOf(collection, record) {
  if (collection === 'verified_academy_evidence') {
    return recordOfEvidence(record);
  }
  if (collection === 'verified_tasks') {
    keys(record, ['id', 'done']);
    if (typeof record.done !== 'boolean') throw new TypeError('Task done must be boolean');
    return {done: record.done};
  }
  if (collection === 'verified_assessments') {
    keys(record, ['id', 'percent', 'status']);
    if (record.status !== 'verified' || typeof record.percent !== 'number' ||
      !Number.isFinite(record.percent) || record.percent < 0 || record.percent > 100) {
      throw new TypeError('Only verified assessment scores (0..100) are allowed');
    }
    return {status: 'verified', percent: record.percent};
  }
  keys(record, ['id', 'status']);
  if (!['active', 'inactive'].includes(record.status)) {
    throw new TypeError('Enrollment status not supported');
  }
  return {status: record.status};
}
function canonicalJson(input) {
  return JSON.stringify(input); // JSON export preserves explicit canonical record order.
}
function parseImport(raw) {
  if (typeof raw !== 'string' || Buffer.byteLength(raw, 'utf8') > 2 * 1024 * 1024) {
    throw new RangeError('Trusted import exceeds the 2MiB boundary');
  }
  const input = JSON.parse(raw);
  keys(input, ['schemaVersion', 'institutionId', 'uid', 'collection', 'records']);
  if (input.schemaVersion !== 1 || !INSTITUTION.test(input.institutionId) ||
    !UID.test(input.uid) || !Object.hasOwn(SOURCES, input.collection) ||
    !Array.isArray(input.records) || !input.records.length || input.records.length > 400) {
    throw new TypeError('Invalid import schema/identity/record count');
  }
  const seen = new Set();
  const documents = input.records.map(record => {
    if (!plainObject(record)) {
      throw new TypeError('Invalid official record');
    }
    const evidence = input.collection === 'verified_academy_evidence';
    const id = evidence
      ? evidenceId({institutionId:input.institutionId,uid:input.uid,record})
      : record.id;
    if (typeof id !== 'string' || !DOC_ID.test(id) || seen.has(id)) {
      throw new TypeError('Invalid or duplicate official record identifier');
    }
    seen.add(id);
    return {id, fields: recordOf(input.collection, record)};
  });
  const canonical = {schemaVersion: 1, institutionId: input.institutionId,
    uid: input.uid, collection: input.collection, records: documents
      .map(d => ({id: d.id, ...d.fields})).sort((a, b) => a.id.localeCompare(b.id, 'en'))};
  const sha256 = crypto.createHash('sha256').update(canonicalJson(canonical)).digest('hex');
  return {institutionId: input.institutionId, uid: input.uid,
    collection: input.collection, documents, sha256};
}
module.exports = {parseImport, recordOf, SOURCES};
