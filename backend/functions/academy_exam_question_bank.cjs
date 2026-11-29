'use strict';
const {txAll}=require('./tx_all.cjs');

const D = require('./academy_department_enterprise_logic.cjs');
const T = require('./academy_department_enterprise_transaction.cjs');
const {questions} = require('./academy_examination_logic.cjs');

const {selectRandom,selectByKind,validateQuotas,previewByKind} = require('./academy_exam_random_selection.cjs');

const BANK = 'academy_exam_question_bank';
const AUDIT = 'academy_exam_question_bank_audit';
const PAGE_SIZE = 16;
const STATUS = new Set(['active', 'archived']);
const KINDS = new Set(['multiple_choice', 'true_false', 'short_answer', 'essay', 'practical']);
const QUESTION_FIELDS = ['id', 'kind', 'stem', 'points', 'outcomeIds', 'options', 'rubric'];
const ACTION_FIELDS = {
  list: ['cursor', 'status', 'kind', 'search'],
  get: ['questionId'],
  pick: ['rows'],
  randomPick: ['rows', 'count'],
  blueprintPick: ['rows', 'quotas'],
  blueprintPreview: ['rows', 'quotas'],
  save: ['expectedRevision', 'question'],
  archive: ['expectedRevision', 'questionId'],
  restore: ['expectedRevision', 'questionId'],
};

function onlyFields(value, keys) {
  return value !== null && typeof value === 'object' && !Array.isArray(value) &&
    Object.keys(value).every(key => keys.includes(key));
}

function checkRevision(revision) {
  if (!Number.isSafeInteger(revision) || revision < 0 || revision >= Number.MAX_SAFE_INTEGER) {
    throw new Error('invalid_revision');
  }
}

function normalizeQuestion(raw) {
  if (!onlyFields(raw, QUESTION_FIELDS) || Buffer.byteLength(JSON.stringify(raw), 'utf8') > 49152) {
    throw new Error('invalid_bank_question');
  }
  const [question] = questions([raw]);
  if (!question.outcomeIds.length) throw new Error('missing_outcome_mapping');
  // The same ID later becomes a map-field name in the student's Firestore submission.
  if (/^__.*__$/.test(question.id)) throw new Error('invalid_identifier');
  return question;
}

function validate(input) {
  const fields = ['institutionId', 'departmentId', 'expectedActorUid', 'action'];
  if (!input || !Object.hasOwn(ACTION_FIELDS, input.action) ||
      !onlyFields(input, [...fields, ...ACTION_FIELDS[input.action]])) {
    throw new Error('invalid_bank_request');
  }
  D.assertInstitution(input.institutionId);
  D.assertId(input.departmentId);
  if (Object.hasOwn(input, 'expectedActorUid')) D.assertUid(input.expectedActorUid);
  if (['get', 'archive', 'restore'].includes(input.action)) D.assertId(input.questionId);
  if (['save', 'archive', 'restore'].includes(input.action)) checkRevision(input.expectedRevision);
  if (input.action === 'list') {
    if (input.cursor != null) D.assertId(input.cursor);
    if ((input.status != null && !STATUS.has(input.status)) || (input.kind != null && !KINDS.has(input.kind)) ||
        (input.search != null && (typeof input.search !== 'string' || input.search.length > 100))) {
      throw new Error('invalid_bank_filter');
    }
  }
  if (['pick', 'randomPick', 'blueprintPick', 'blueprintPreview'].includes(input.action)) {
    if (input.action === 'randomPick' && (!Number.isSafeInteger(input.count) || input.count < 1 || input.count > Math.min(20, input.rows?.length ?? 0))) throw new Error('invalid_random_count');
    if (!Array.isArray(input.rows) || input.rows.length < 1 || input.rows.length > (input.action === 'pick' ? 20 : 100)) {
      throw new Error('invalid_bank_selection');
    }
    if (['blueprintPick','blueprintPreview'].includes(input.action)) validateQuotas(input.quotas);
    const seen = new Set();
    for (const row of input.rows) {
      if (!onlyFields(row, ['questionId', 'expectedRevision'])) throw new Error('invalid_bank_selection');
      D.assertId(row.questionId);
      checkRevision(row.expectedRevision);
      if (seen.has(row.questionId)) throw new Error('duplicate_question');
      seen.add(row.questionId);
    }
  }
}

function docId(departmentId, questionId) {
  // '~' is outside the identifier alphabet, preserving both uniqueness and ID ordering.
  return 'qb_' + departmentId + '~' + questionId;
}

function publicRow(row) {
  return {question: row.question, status: row.status, revision: row.revision};
}

async function verifyRow(ctx, doc) {
  if (!doc.exists) throw new Error('not_found');
  const row = doc.data();
  if (row.institutionId !== ctx.institutionId || row.departmentId !== ctx.departmentId ||
      doc.id !== docId(ctx.departmentId, D.assertId(row.question?.id)) ||
      !Number.isSafeInteger(row.revision) || row.revision < 1 || !STATUS.has(row.status)) {
    throw new Error('bank_integrity_failed');
  }
  const receipts = await txAll([row.revision, ...(row.revision > 1 ? [row.revision - 1] : [])]
    .map(revision => ctx.tx.get(ctx.audit.doc(doc.id + '_r' + revision))));
  const latest = receipts[0].data();
  if (!latest?.snapshot || latest.digest !== D.digestState(row) ||
      latest.digest !== D.digestState(latest.snapshot)) throw new Error('bank_integrity_failed');
  if (row.revision === 1) {
    if (row.priorDigest !== null) throw new Error('bank_integrity_failed');
  } else {
    const previous = receipts[1].data();
    if (!previous?.snapshot || previous.digest !== row.priorDigest ||
        previous.snapshot.revision !== row.revision - 1 || previous.snapshot.question?.id !== row.question.id ||
        previous.snapshot.institutionId !== ctx.institutionId || previous.snapshot.departmentId !== ctx.departmentId ||
        previous.digest !== D.digestState(previous.snapshot)) throw new Error('bank_integrity_failed');
  }
  return row;
}

function searchText(value) {
  return value.normalize('NFKC').toLowerCase().replace(/[\u0640\u064B-\u065F\u0670]/g, '')
    .replace(/[أإآٱ]/g, 'ا').replace(/\s+/g, ' ').trim();
}

async function list(ctx, input) {
  const {departmentId} = ctx;
  const group = departmentId + '|' + (input.status ?? 'active');
  // A single equality index per query suffices, including when filtering by kind.
  let query = input.kind ? ctx.bank.where('kindGroup', '==', group + '|' + input.kind) :
    ctx.bank.where('statusGroup', '==', group);
  query = query.orderBy('__name__');
  if (input.cursor != null) query = query.startAfter(docId(departmentId, input.cursor));
  const snap = await ctx.tx.get(query.limit(PAGE_SIZE + 1));
  const docs = snap.docs.slice(0, PAGE_SIZE);
  const rows = await txAll(docs.map(doc => verifyRow(ctx, doc)));
  const needle = searchText(input.search ?? '');
  const matches = rows.filter(({question}) => [question.id, question.stem, ...question.outcomeIds]
    .some(value => searchText(value).includes(needle)));
  return {items: matches.map(publicRow), nextCursor: snap.size > PAGE_SIZE ? rows.at(-1).question.id : null};
}

async function get(ctx, questionId) {
  return verifyRow(ctx, await ctx.tx.get(ctx.bank.doc(docId(ctx.departmentId, questionId))));
}

async function pick(ctx, rows) {
  const items = await txAll(rows.map(async ({questionId, expectedRevision}) => {
    const row = await get(ctx, questionId);
    if (row.revision !== expectedRevision) throw new Error('revision_conflict');
    if (row.status !== 'active') throw new Error('question_archived');
    return publicRow(row);
  }));
  return {items};
}

async function change(ctx, auth, input, question, now) {
  const id = docId(ctx.departmentId, question?.id ?? input.questionId);
  const ref = ctx.bank.doc(id);
  const snap = await ctx.tx.get(ref);
  const prior = snap.exists ? await verifyRow(ctx, snap) : null;
  if (!prior && input.action !== 'save') throw new Error('not_found');
  if ((prior?.revision ?? 0) !== input.expectedRevision) throw new Error('revision_conflict');
  if (input.action === 'save' && prior?.status === 'archived') throw new Error('question_archived');
  if (input.action === 'archive' && prior.status !== 'active' ||
      input.action === 'restore' && prior.status !== 'archived') throw new Error('invalid_transition');
  const status = input.action === 'archive' ? 'archived' : 'active';
  const value = question ?? prior.question;
  const statusGroup = ctx.departmentId + '|' + status;
  const next = {institutionId: ctx.institutionId, departmentId: ctx.departmentId, question: value,
    status, statusGroup, kindGroup: statusGroup + '|' + value.kind, revision: input.expectedRevision + 1,
    action: input.action, actorUid: auth.uid, at: now(), priorDigest: prior ? D.digestState(prior) : null};
  ctx.tx.set(ref, next);
  ctx.tx.create(ctx.audit.doc(id + '_r' + next.revision), {snapshot: next, digest: D.digestState(next)});
  return publicRow(next);
}

async function runExamQuestionBank({db, auth, input, getUser, now = () => new Date().toISOString()}) {
  validate(input);
  const {institutionId, departmentId, action} = input;
  D.assertActor(auth, institutionId);
  if (input.expectedActorUid !== undefined && input.expectedActorUid !== auth.uid) throw new Error('permission_denied');
  const user = await getUser(auth.uid);
  if (!user || user.uid !== auth.uid || user.disabled || !user.emailVerified ||
      user.customClaims?.institutionId !== institutionId || user.customClaims?.role !== auth.token.role) {
    throw new Error('permission_denied');
  }
  const question = action === 'save' ? normalizeQuestion(input.question) : null;
  const paths = T.paths(db, institutionId, departmentId);
  const right = ['list', 'get', 'pick', 'randomPick', 'blueprintPick', 'blueprintPreview'].includes(action) ? 'view' : 'edit';
  return db.runTransaction(async tx => {
    await T.publishedDepartment(tx, paths.catalog, institutionId, departmentId);
    const grant = await T.accessFor(tx, paths, auth, right);
    if (grant.institutionId !== institutionId) throw new Error('department_permission_denied');
    const ctx = {tx, institutionId, departmentId, bank: paths.root.collection(BANK), audit: paths.root.collection(AUDIT)};
    switch (action) {
      case 'list': return list(ctx, input);
      case 'get': return publicRow(await get(ctx, input.questionId));
      case 'pick': return pick(ctx, input.rows);
      case 'randomPick': {
        const {items} = await pick(ctx, input.rows);
        return {items: selectRandom(items, input.count)};
      }
      case 'blueprintPreview': {
        const {items} = await pick(ctx,input.rows);
        return previewByKind(items,input.quotas);
      }
      case 'blueprintPick': {
        const {items} = await pick(ctx,input.rows);
        return {items:selectByKind(items,input.quotas)};
      }
      default: return change(ctx, auth, input, question, now);
    }
  });
}

module.exports = {runExamQuestionBank};
