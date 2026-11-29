'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {txAll} = require('../functions/tx_all.cjs');

const later = (ms, value, fail) => new Promise((resolve, reject) =>
  setTimeout(() => (fail ? reject(new Error(value)) : resolve(value)), ms));

test('resolves values in input order like Promise.all', async () => {
  assert.deepEqual(await txAll([later(20, 'a'), later(1, 'b'), 'c']), ['a', 'b', 'c']);
  assert.deepEqual(await txAll([]), []);
});

test('waits for every sibling before rejecting (no read left in flight)', async () => {
  let siblingDone = false;
  const sibling = later(40, 'read').then(v => { siblingDone = true; return v; });
  await assert.rejects(txAll([later(1, 'invalid_mark', true), sibling]), /invalid_mark/);
  assert.equal(siblingDone, true, 'rejection happened only after the sibling settled');
});

test('rejects with the first failure in input order', async () => {
  await assert.rejects(txAll([later(30, 'first', true), later(1, 'second', true)]), /first/);
});

test('accepts any iterable, like Promise.all', async () => {
  assert.deepEqual(await txAll(new Set([later(1, 1), 2])), [1, 2]);
});
