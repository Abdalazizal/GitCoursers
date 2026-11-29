'use strict';
const {randomInt} = require('node:crypto');
function selectRandom(items, count, draw = randomInt) {
  if (!Array.isArray(items) || !Number.isSafeInteger(count) || count < 1 || count > items.length) throw new Error('invalid_random_count');
  const copy = items.slice();
  for (let i = 0; i < count; i++) {
    const j = draw(i, copy.length);
    if (!Number.isSafeInteger(j) || j < i || j >= copy.length) throw new Error('invalid_random_draw');
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy.slice(0, count);
}
const kinds = ['multiple_choice','true_false','short_answer','essay','practical'];
function validateQuotas(q) {
  if (!q || typeof q !== 'object' || Array.isArray(q) || !Object.keys(q).length || Object.keys(q).some(k => !kinds.includes(k) || !Number.isSafeInteger(q[k]) || q[k] < 0 || q[k] > 20) || Object.values(q).reduce((a,b)=>a+b,0) < 1 || Object.values(q).reduce((a,b)=>a+b,0) > 20) throw Error('invalid_quotas');
}
function validateCandidates(items) {
  if (!Array.isArray(items) || items.some(x => !x || !x.question || !kinds.includes(x.question.kind))) throw Error("invalid_bank_selection");
  const ids = items.map(x => x.id ?? x.question.id).filter(x => x != null);
  if (new Set(ids).size !== ids.length) throw Error("duplicate_bank_selection");
}
function selectByKind(items, quotas, draw = randomInt) {
  validateQuotas(quotas);
  validateCandidates(items);
  const result=[];
  for (const kind of kinds) {
    const count=quotas[kind] || 0;
    if (!count) continue;
    const pool=items.filter(x=>x.question?.kind===kind);
    if (pool.length<count) throw Error('insufficient_questions');
    result.push(...selectRandom(pool,count,draw));
  }
  return selectRandom(result,result.length,draw);
}
function previewByKind(items, quotas) {
  validateQuotas(quotas);
  validateCandidates(items);
  const distribution = kinds.map(kind => {
    const requested = quotas[kind] || 0;
    const available = items.filter(item => item.question?.kind === kind).length;
    return {kind, requested, available, shortage: Math.max(0, requested - available)};
  });
  return {distribution, requested: distribution.reduce((n,x)=>n+x.requested,0), feasible: distribution.every(x=>x.shortage===0)};
}
module.exports = {selectRandom,selectByKind,validateQuotas,previewByKind};
