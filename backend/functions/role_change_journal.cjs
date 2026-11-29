'use strict';
/**
 * Write-ahead authorization journal. Firebase Auth and Firestore cannot share
 * one transaction. This durable PENDING receipt must exist BEFORE mutating
 * Auth claims. Any interrupted action is flagged for manual reconciliation;
 * concurrent or replayed tickets never silently modify the role again.
 */
const crypto = require('node:crypto');
const STATES = new Set(['pending','committed','reconcile_required']);
function roleReceiptId(plan, project) {
  if (!plan || !plan.uid || !plan.ticket || !plan.role || !project) {
    throw new TypeError('A reviewed role plan and project are required');
  }
  // A reviewed ticket is single-use within its project, even if the target
  // account or requested role changes between submissions.
  return `role_${crypto.createHash('sha256').update(JSON.stringify([
    project, plan.ticket,
  ])).digest('hex')}`;
}
async function reserveRoleChange(db, plan, project, serverTimestamp) {
  if (!db || !plan || !project || typeof serverTimestamp !== 'function') {
    throw new TypeError('Missing provisioning dependencies');
  }
  const path = db.collection('role_provisioning_audit').doc(roleReceiptId(plan,project));
  const result = await db.runTransaction(async tx => {
    const old = await tx.get(path);
    if (old.exists) {
      const prior = old.data();
      if (!STATES.has(prior?.status) || prior.uid !== plan.uid ||
          prior.role !== plan.role || prior.project !== project ||
          prior.ticket !== plan.ticket) throw new Error('Invalid role receipt');
      // The grant must never be repeated without a fresh ticket. Even a
      // committed receipt requires a new ticket for subsequent changes.
      throw new Error('Change ticket already reserved; reconcile before retry');
    }
    tx.create(path,{uid:plan.uid,institutionId:plan.institutionId,
      role:plan.role,previousRole:plan.previousRole,
      operator:plan.operator,secondApprover:plan.secondApprover,
      ticket:plan.ticket,project,status:'pending',createdAt:serverTimestamp()});
    return {path};
  });
  return result;
}
async function finalizeRoleChange(path, status, serverTimestamp, details) {
  if (!path || !['committed','reconcile_required'].includes(status)) {
    throw new TypeError('Role finalization status is invalid');
  }
  const safeStage = ['auth-update','token-revocation','audit-finalization'].includes(details)
    ? details : 'audit-finalization';
  await path.update({status,stage:safeStage,updatedAt:serverTimestamp()});
}
module.exports={roleReceiptId,reserveRoleChange,finalizeRoleChange};
