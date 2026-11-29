'use strict';
/**
 * Administrative verified-record import with a commit-time audit invariant.
 * One Firestore transaction contains: anti-replay receipt, all verified source
 * writes, and the audit document. There is no "records succeeded but audit
 * failed" window. No Admin SDK is required to unit-test this module.
 *
 * Only additive upserts with identical existing values are permitted. A
 * correction to a verified result requires a distinct reviewed correction
 * workflow; this importer never silently overwrites official academic facts.
 */
const ID = /^[a-f0-9]{64}$/;
const {createHash} = require('node:crypto');
const {parseImport} = require('./verified_records.cjs');
const TICKET = /^SHCA-[A-Za-z0-9-]{8,80}$/;
function verifyBatch(batch) {
  if (!batch || !Array.isArray(batch.documents)) return false;
  try {
    // Reconstruct the canonical export and independently verify its digest.
    const raw = JSON.stringify({schemaVersion:1, institutionId:batch.institutionId,
      uid:batch.uid, collection:batch.collection,
      records:batch.documents.map(doc => batch.collection === 'verified_academy_evidence'
        ? {...doc.fields} : {id:doc.id, ...doc.fields})});
    const verified = parseImport(raw);
    return verified.sha256 === batch.sha256 &&
      verified.documents.every((doc,i)=>doc.id===batch.documents[i].id);
  } catch (_) {return false;}
}
function approvedImport({batch, project, expectedSha256, ticket, owner}) {
  if (!batch || !ID.test(batch.sha256) || batch.sha256 !== expectedSha256 ||
      !verifyBatch(batch) ||
      !TICKET.test(ticket || '') || typeof project !== 'string' ||
      !/^[a-z][a-z0-9-]{4,60}$/.test(project) ||
      !owner || owner.disabled || owner.emailVerified !== true ||
      owner.customClaims?.institutionId !== batch.institutionId ||
      owner.uid !== batch.uid ||
      !Array.isArray(batch.documents) || batch.documents.length < 1 ||
      batch.documents.length > 400 ||
      !['verified_tasks','verified_assessments','verified_enrollments',
        'verified_academy_evidence'].includes(batch.collection) ||
      (batch.collection === 'verified_academy_evidence' && batch.documents.length > 200)) {
    throw new Error('Official import rejected: source, identity, digest, or ticket invalid');
  }
  // The source label for internal institutional approvals is reserved for
  // independently reviewed Cloud Functions. An imported CSV cannot impersonate it.
  if(batch.collection==='verified_academy_evidence' && batch.documents.some(doc=>
    doc.fields.sourceSystem==='academy_internal'))
    throw new Error('Internal institutional evidence cannot be imported');
  return Object.freeze({receiptId: `imp_${batch.sha256}`,
    path: `users/${batch.uid}/${batch.collection}`, project, ticket});
}
function equalRecord(current, expected) {
  if (!current || typeof current !== 'object') return false;
  return Object.entries(expected).every(([key, value]) =>
    Object.hasOwn(current, key) && current[key] === value);
}
async function commitOfficialImport({db, batch, plan, serverTimestamp}) {
  if (!db || !batch || !plan || typeof serverTimestamp !== 'function' ||
      plan.receiptId !== `imp_${batch.sha256}` ||
      plan.path !== `users/${batch.uid}/${batch.collection}` ||
      !verifyBatch(batch)) {
    throw new TypeError('An approved import plan and server timestamp are required');
  }
  if(batch.collection==='verified_academy_evidence' && batch.documents.some(doc=>
    doc.fields.sourceSystem==='academy_internal'))
    throw new Error('Internal institutional evidence cannot be imported');
  const audit = db.collection('official_import_audit').doc(plan.receiptId);
  const records = batch.documents.map(item => ({
    ref: db.doc(`${plan.path}/${item.id}`), fields: item.fields,
  }));
  const evidence = batch.collection === 'verified_academy_evidence';
  const indexed = evidence ? records.map((item,i) => ({
    ref: db.doc(`institutions/${batch.institutionId}/academy_evidence/${batch.uid}_${batch.documents[i].id}`),
    fields:{...item.fields, studentUid:batch.uid,institutionId:batch.institutionId},
  })) : [];
  return db.runTransaction(async tx => {
    // Every read happens before the first write, as Firestore transactions require.
    const priorReceipt = await tx.get(audit);
    if (priorReceipt.exists) {
      const stored = priorReceipt.data();
      if (stored?.sha256 !== batch.sha256 || stored?.project !== plan.project ||
          stored?.institutionId !== batch.institutionId ||
          stored?.uid !== batch.uid || stored?.status !== 'committed' ||
          stored?.collection !== batch.collection ||
          stored?.recordCount !== batch.documents.length ||
          stored?.changeTicket !== plan.ticket) {
        throw new Error('Existing audit receipt cannot be trusted');
      }
      return {alreadyApplied: true, inserted: 0, unchanged: batch.documents.length};
    }
    const snapshots = [];
    // Read sequentially to preserve a simple fake-db testing contract and
    // stay strictly within Firestore's read-before-write requirements.
    for (const item of records) snapshots.push(await tx.get(item.ref));
    const indexedSnapshots=[];
    for(const item of indexed) indexedSnapshots.push(await tx.get(item.ref));
    const catalog=new Map();
    if (evidence) {
      const ids=new Set(records.map(r=>r.fields.disciplineId));
      for(const id of ids) {
        const ref=db.doc(`institutions/${batch.institutionId}/academy_catalog/${id}`);
        const snap=await tx.get(ref);
        if(!snap.exists || snap.data().type!=='discipline' ||
            snap.data().institutionId!==batch.institutionId ||
            snap.data().recordId!==id ||
            snap.data().status!=='published' || !snap.data().parentId)
          throw new Error('Academic evidence requires a published specialization');
        catalog.set(id,snap.data().parentId);
      }
      for(const id of new Set(catalog.values())) {
        const snap=await tx.get(db.doc(`institutions/${batch.institutionId}/academy_catalog/${id}`));
        if(!snap.exists || snap.data().type!=='field' ||
            snap.data().institutionId!==batch.institutionId ||
            snap.data().recordId!==id || snap.data().status!=='published')
          throw new Error('Academic evidence requires a published parent field');
      }
    }
    let inserted = 0;
    for (let i = 0; i < records.length; i++) {
      const prior = snapshots[i];
      const current = prior.exists ? prior.data() : null;
      if (prior.exists && (current.institutionId !== batch.institutionId ||
          !equalRecord(current, records[i].fields))) {
        throw new Error('A verified record differs; use a separately reviewed correction workflow');
      }
      if(evidence) {
        const indexedPrior=indexedSnapshots[i];
        const indexedCurrent=indexedPrior.exists?indexedPrior.data():null;
        if(prior.exists!==indexedPrior.exists ||
            (indexedPrior.exists && !equalRecord(indexedCurrent,{
              ...indexed[i].fields,fieldId:catalog.get(records[i].fields.disciplineId)}))) {
          throw new Error('Academic evidence index differs from its canonical record');
        }
      }
      if (!prior.exists) inserted++;
    }
    for (let i = 0; i < records.length; i++) {
      if (snapshots[i].exists) continue;
      tx.create(records[i].ref, {...records[i].fields,
        institutionId: batch.institutionId, importedAt: serverTimestamp()});
      if(evidence) tx.create(indexed[i].ref, {...indexed[i].fields,
        fieldId:catalog.get(records[i].fields.disciplineId),
        auditReceiptId:plan.receiptId,importedAt:serverTimestamp()});
    }
    tx.create(audit, {status:'committed', sha256:batch.sha256,
      uid:batch.uid, institutionId:batch.institutionId,
      collection:batch.collection, recordCount:batch.documents.length,
      inserted, unchanged:batch.documents.length - inserted,
      changeTicket:plan.ticket, project:plan.project,
      appliedAt:serverTimestamp()});
    return {alreadyApplied:false, inserted,
      unchanged:batch.documents.length - inserted};
  });
}
module.exports = {approvedImport, equalRecord, commitOfficialImport, verifyBatch};
