'use strict';
/** Controlled administrative provisioning. Dry-run by default; never callable
 * from Flutter. ADC credentials are only used by a trusted administrator. */
const {planRoleChange} = require('../functions/role_policy.cjs');
const {reserveRoleChange,finalizeRoleChange} = require('../functions/role_change_journal.cjs');
const {argv,env} = process;
const uid = argv[2], institutionId = argv[3], role = argv[4];
const apply = argv.includes('--apply');
const project = argv.find(s=>s.startsWith('--project='))?.slice('--project='.length);
async function main() {
  if (!uid || !institutionId || !role || !project ||
    !/^[a-z][a-z0-9-]{4,60}$/.test(project) ||
    env.GOOGLE_CLOUD_PROJECT !== project) {
    throw new Error('Usage: set-role <uid> <institution> <role> --project=<matching-project> [--apply]');
  }
  if (!/^SHCA-[A-Za-z0-9-]{8,80}$/.test(env.SHCA_ROLE_PROVISIONING_APPROVED || '')) {
    throw new Error('A change ticket in SHCA_ROLE_PROVISIONING_APPROVED is mandatory');
  }
  const {initializeApp, applicationDefault} = require('firebase-admin/app');
  const {getAuth} = require('firebase-admin/auth');
  const {getFirestore,FieldValue} = require('firebase-admin/firestore');
  initializeApp({credential: applicationDefault(),projectId:project});
  const auth=getAuth(), user=await auth.getUser(uid);
  const plan=planRoleChange({uid,institutionId,role,user,
    operator:env.SHCA_OPERATOR_ID,secondApprover:env.SHCA_SECOND_APPROVER,
    ticket:env.SHCA_ROLE_PROVISIONING_APPROVED});
  console.log(JSON.stringify({mode:apply?'APPLY':'PREVIEW ONLY',uid,institutionId,
    role,previousRole:plan.previousRole,project,changeTicket:plan.ticket}));
  if (!apply) return;
  // No irreversible Auth change is attempted until the immutable, auditable
  // PENDING record exists. A crash or 403 cannot leave an unaudited grant.
  const db = getFirestore();
  const {path: receipt} = await reserveRoleChange(db,plan,project,
    () => FieldValue.serverTimestamp());
  let stage = 'auth-update';
  try {
    await auth.setCustomUserClaims(uid,plan.claims);
    stage = 'token-revocation';
    await auth.revokeRefreshTokens(uid);
    stage = 'audit-finalization';
    await finalizeRoleChange(receipt,'committed',
      () => FieldValue.serverTimestamp(),stage);
  } catch (_) {
    try {
      await finalizeRoleChange(receipt,'reconcile_required',
        () => FieldValue.serverTimestamp(),stage);
    } catch (_) { /* PENDING already exists and will be identified in review. */ }
    throw new Error(`CRITICAL: role provisioning interrupted at ${stage}; `+
      'ticket is reserved and requires administrative reconciliation');
  }
  console.log('Role provisioned, refresh tokens revoked, audit stored.');
}
if (require.main === module) main().catch(e=>{console.error(e.message);process.exitCode=1;});
module.exports = {main};
