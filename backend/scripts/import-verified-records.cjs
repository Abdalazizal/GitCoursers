'use strict';
/**
 * Administrative import of actual verified school records, not demo values.
 * Dry-run by default. Writes only after both review and change-ticket approval.
 * No Firebase credentials are loaded for the dry-run validation path.
 *
 * node backend/scripts/import-verified-records.cjs ./official.json
 * GOOGLE_CLOUD_PROJECT=<id> SHCA_VERIFIED_IMPORT_APPROVED=<ticket> \
 * node backend/scripts/import-verified-records.cjs ./official.json --apply \
 *   --project=<id> --sha256=<digest>
 */
const fs = require('node:fs');
const {parseImport} = require('../functions/verified_records.cjs');
const {approvedImport, commitOfficialImport} = require('../functions/official_import_transaction.cjs');
async function run(argv = process.argv.slice(2), env = process.env) {
  if (argv.length < 1 || !fs.existsSync(argv[0])) {
    throw new Error('Pass an existing trusted export JSON file; no interactive data is accepted.');
  }
  const batch = parseImport(fs.readFileSync(argv[0], 'utf8'));
  const applied = argv.includes('--apply');
  const option = p => argv.find(item => item.startsWith(`--${p}=`))?.slice(p.length + 3);
  console.log(JSON.stringify({mode: applied ? 'APPLY REQUESTED' : 'DRY RUN ONLY',
    institutionId: batch.institutionId, collection: batch.collection,
    recordCount: batch.documents.length, sha256: batch.sha256}, null, 2));
  if (!applied) return;
  const project = option('project');
  const expected = option('sha256');
  if (!project || !/^[a-z][a-z0-9-]{4,60}$/.test(project) ||
    env.GOOGLE_CLOUD_PROJECT !== project ||
    expected !== batch.sha256 ||
    !/^SHCA-[A-Za-z0-9-]{8,80}$/.test(env.SHCA_VERIFIED_IMPORT_APPROVED || '')) {
    throw new Error('Refused: require project match, reviewed checksum and an explicit SHCA change ticket.');
  }
  const {initializeApp, applicationDefault} = require('firebase-admin/app');
  const {getFirestore, FieldValue} = require('firebase-admin/firestore');
  const {getAuth} = require('firebase-admin/auth');
  initializeApp({credential: applicationDefault(), projectId: project});
  const db = getFirestore();
  const owner = await getAuth().getUser(batch.uid);
  const plan = approvedImport({batch, project, expectedSha256: expected,
    ticket: env.SHCA_VERIFIED_IMPORT_APPROVED, owner});
  const outcome = await commitOfficialImport({db, batch, plan,
    serverTimestamp: () => FieldValue.serverTimestamp()});
  // All records and the audit receipt committed atomically, or none did.
  console.log(JSON.stringify({status: outcome.alreadyApplied ? 'ALREADY APPLIED' : 'COMMITTED',
    inserted:outcome.inserted, unchanged:outcome.unchanged, receipt:plan.receiptId}));
}
if (require.main === module) run().catch(err => { console.error(err.message); process.exitCode = 1; });
module.exports = {run};
