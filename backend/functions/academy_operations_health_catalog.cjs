'use strict';
// Fixed, institution-scoped aggregate queries; no caller-supplied collection or filter.
const DOMAINS=Object.freeze({
 delivery:{collection:'academy_learning_delivery_jobs',status:'status',states:['queued','sending','accepted','skipped','failed'],attention:['failed']},
 walletAudit:{collection:'academy_wallet_audit_jobs',status:'status',states:['running','complete','cancelled','stale','repaired','invalid'],attention:['stale','invalid']},
 backfill:{collection:'academy_backfill_plans',status:'status',states:['ready','pending','executing','complete','cancelled','capped'],attention:['pending','capped']},
 recommendations:{collection:'academy_recommendation_walks',status:'status',states:['scanning','complete','cancelled','capped'],attention:['capped']},
 approvals:{collection:'academy_award_revocation_requests',status:'status',states:['pending','approved','rejected','cancelled','expired'],attention:['pending']},
});
module.exports={DOMAINS};
