'use strict';
// Promise.all for code that runs inside Firestore transactions.
//
// Promise.all rejects as soon as one promise rejects, while the others are
// still running. Inside a transaction callback that means the transaction is
// rolled back while sibling reads (tx.get) are still in flight; those reads
// then arrive after the rollback and can hold document locks until the lock
// timeout, blocking unrelated writes (found in V6.206 by the exam lifecycle
// emulator test: a marking batch with one invalid row left the catalog, access
// and audit documents locked).
//
// txAll waits for every promise, then rejects with the first failure in input
// order, or resolves with the values in input order, exactly like Promise.all.
async function txAll(promises) {
  const settled = await Promise.allSettled(promises);
  const failed = settled.find(r => r.status === 'rejected');
  if (failed) throw failed.reason;
  return settled.map(r => r.value);
}

module.exports = {txAll};
