'use strict';

const {randomBytes} = require('node:crypto');
const {digestState} = require('./academy_department_enterprise_logic.cjs');
const {buildExam,verifyExamAudit} = require('./academy_examination_logic.cjs');

const HASH = /^[0-9a-f]{64}$/;
const collection = 'academy_exam_objective_keys';
const objective = q => q.kind === 'true_false' || q.kind === 'multiple_choice';

function plainMap(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  return prototype === Object.prototype || prototype === null;
}

function normalizedKeys(exam, input) {
  if (!plainMap(input)) throw new Error('invalid_exam_answer_keys');
  const ids = Object.keys(input);
  if (ids.length === 0) return {};
  const questions = exam.questions.filter(objective);
  if (questions.length !== ids.length) throw new Error('incomplete_exam_answer_keys');
  return Object.fromEntries(questions.map(q => {
    if (!Object.hasOwn(input,q.id)) throw new Error('incomplete_exam_answer_keys');
    const answer = input[q.id];
    const allowed = q.kind === 'true_false' ? ['true','false'] : q.options;
    if (typeof answer !== 'string' || !allowed.includes(answer)) throw new Error('invalid_exam_answer_keys');
    return [q.id,answer];
  }));
}

function semantics(exam) {
  // Answers address stable question IDs. Reordering whole questions can
  // preserve a key; a change to a stem, option order, score or outcome needs
  // a fresh explicit key (or an explicit reset to manual grading).
  const rows = exam.questions.filter(objective).map(({id,kind,stem,options,points,outcomeIds}) =>
    ({id,kind,stem,options,points,outcomeIds:[...outcomeIds].sort()}));
  rows.sort((a,b)=>a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
  return digestState({questions:rows});
}

function paperDigest(exam) {
  return digestState({definition:buildExam(exam)});
}

function assertScope(root,exam) {
  if (!exam || !root || exam.institutionId !== root.id) throw new Error('exam_key_integrity_failed');
}

async function readObjectiveKeys(tx,root,exam) {
  assertScope(root,exam);
  // Also validate a legacy manual definition before treating an absent pin
  // as manual. Removing the pin from a keyed exam must fail closed.
  await verifyExamAudit(tx,root,exam);
  if (!Object.hasOwn(exam,'objectiveKey')) return {};
  const pin = exam.objectiveKey;
  if (!plainMap(pin) || !Number.isSafeInteger(pin.revision) || pin.revision < 1 ||
      pin.revision > exam.revision || typeof pin.enabled !== 'boolean' ||
      typeof pin.digest !== 'string' || !HASH.test(pin.digest))
    throw new Error('exam_key_integrity_failed');
  const doc = await tx.get(root.collection(collection).doc(exam.examId+'_r'+pin.revision));
  const row = doc.data();
  if (!doc.exists || !row || row.schemaVersion !== 1 || row.revision !== pin.revision ||
      row.institutionId !== root.id || row.examId !== exam.examId || row.departmentId !== exam.departmentId ||
      typeof row.salt !== 'string' || !HASH.test(row.salt) || row.paperDigest !== paperDigest(exam) ||
      digestState({snapshot:row}) !== pin.digest)
    throw new Error('exam_key_integrity_failed');
  const keys = normalizedKeys(exam,row.answerKeys);
  if ((Object.keys(keys).length > 0) !== pin.enabled) throw new Error('exam_key_integrity_failed');
  return keys;
}

async function fileObjectiveKeys(tx,root,draft,previous,input) {
  assertScope(root,draft);
  const previousKeys = previous ? await readObjectiveKeys(tx,root,previous) : {};
  let answers;
  if (Object.hasOwn(input,'answerKeys')) {
    answers = normalizedKeys(draft,input.answerKeys);
  } else {
    if (Object.keys(previousKeys).length && semantics(previous) !== semantics(draft))
      throw new Error('exam_answer_keys_must_be_confirmed');
    answers = normalizedKeys(draft,previousKeys);
  }
  const row = {schemaVersion:1,institutionId:root.id,departmentId:draft.departmentId,examId:draft.examId,
    revision:draft.revision,paperDigest:paperDigest(draft),answerKeys:answers,salt:randomBytes(32).toString('hex')};
  // Only the salted commitment is stored on the signed exam. The salt and
  // the small answer space are never exposed through definition projections.
  tx.create(root.collection(collection).doc(draft.examId+'_r'+draft.revision),row);
  return {revision:draft.revision,digest:digestState({snapshot:row}),enabled:Object.keys(answers).length>0};
}

module.exports = {fileObjectiveKeys,readObjectiveKeys};
