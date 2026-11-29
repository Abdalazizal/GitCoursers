'use strict';
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldValue, AggregateField} = require('firebase-admin/firestore');
const {onDocumentWritten} = require('firebase-functions/v2/firestore');
const {onSchedule} = require('firebase-functions/v2/scheduler');
const {logger} = require('firebase-functions');
const {buildMetrics} = require('./metrics_logic.cjs');
initializeApp();
const db = getFirestore();

// Collection contract: verified_tasks/{id}: {done: true|false};
// verified_assessments/{id}: {status:'verified',percent:0..100};
// verified_enrollments/{id}: {status:'active'|'inactive'}.
// All these are server-produced only. Client writes are denied by rules.
async function rebuildMetrics(uid) {
  if (typeof uid !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    throw new Error('Invalid UID');
  }
  const root = db.collection('users').doc(uid);
  const tasks = root.collection('verified_tasks');
  const results = root.collection('verified_assessments').where('status', '==', 'verified');
  const enrollments = root.collection('verified_enrollments');
  // Aggregations avoid loading thousands of student records to the function.
  const [all, done, scores, active] = await Promise.all([
    tasks.count().get(), tasks.where('done', '==', true).count().get(),
    results.aggregate({count: AggregateField.count(),
      averageScore: AggregateField.average('percent')}).get(),
    enrollments.where('status', '==', 'active').count().get(),
  ]);
  const metrics = buildMetrics({
    tasks: all.data().count, completed: done.data().count,
    courses: active.data().count,
    verifiedResults: scores.data().count,
    averageScore: scores.data().averageScore,
  });
  const doc = root.collection('studio_metrics').doc('current');
  if (metrics === null) {
    await doc.delete(); // no verified sources -> unavailable
    return;
  }
  await doc.set({ownerUid: uid, schemaVersion: 1,
    ...metrics, updatedAt: FieldValue.serverTimestamp()});
}

const trigger = (collection) => onDocumentWritten({
  document: `users/{uid}/${collection}/{recordId}`,
  region: 'us-central1', retry: true,
}, async (event) => {
  try { await rebuildMetrics(event.params.uid); }
  catch (err) {
    logger.error('Studio metrics rebuild failed', {uid: event.params.uid, error: String(err)});
    throw err;
  }
});
exports.rebuildOnTask = trigger('verified_tasks');
exports.rebuildOnAssessment = trigger('verified_assessments');
exports.rebuildOnEnrollment = trigger('verified_enrollments');

// Optional daily freshness backstop for independently provisioned records.
// Production scheduling must be budget-reviewed before deployment.
exports.metricsHealth = onSchedule({schedule: 'every 24 hours',
  region: 'us-central1'}, async () => {
  logger.info('Metrics health tick: on-write triggers active');
});

// Institution-scoped curriculum approval API. Deploy only after configuring claims and rules.
Object.assign(exports,require('./academy_workflow.cjs'));
Object.assign(exports,require('./academy_week_control.cjs')); // V6.40 governed course weeks
Object.assign(exports,require('./academy_daily_schedule.cjs')); // V6.42 governed daily timetables, resource reservations, official-session validation
Object.assign(exports,require('./academy_calendar_connect.cjs')); // Add-on: Google/Microsoft OAuth and governed remote changes
Object.assign(exports,require('./academy_calendar_push.cjs')); // Opt-in FCM reminders and Cloud Scheduler
Object.assign(exports,require('./academy_units.cjs')); // V6.34 independent unit control
Object.assign(exports,require('./academy_unit_lesson_moves.cjs')); // V6.35 independently reviewed unit lesson transfers
Object.assign(exports,require('./academy_unit_batch_proof.cjs')); // V6.38 student large-unit unlock
Object.assign(exports,require('./academy_unit_availability.cjs')); // V6.37 course-level unit policy
Object.assign(exports,require('./academy_unit_secure_assets_callable.cjs')); // short-lived verified student asset access
Object.assign(exports,require('./academy_lesson_assets.cjs'));
Object.assign(exports,require('./academy_training_assignments.cjs'));
Object.assign(exports,require('./academy_practice_quizzes.cjs'));
Object.assign(exports,require('./academy_learning_activity.cjs'));
Object.assign(exports,require('./academy_lesson_completion.cjs')); // V6.29
Object.assign(exports,require('./academy_learning_inbox.cjs')); // V6.31
Object.assign(exports,require('./academy_learning_delivery_callable.cjs')); // V6.177 private delivery queue
Object.assign(exports,require('./academy_training_reminders.cjs')); // V6.32
Object.assign(exports,require('./academy_course_progress.cjs')); // V6.28 // V6.27
Object.assign(exports,require('./academy_verified_analytics.cjs'));
Object.assign(exports,require('./academy_internal_results.cjs'));
Object.assign(exports,require('./academy_imported_evidence_correction.cjs'));
Object.assign(exports,require('./academy_department_enterprise.cjs'));
Object.assign(exports,require('./academy_attendance.cjs'));
Object.assign(exports,require('./academy_attendance_insights.cjs')); // paginated verified internal attendance analytics
Object.assign(exports,require('./academy_department_backup.cjs'));
Object.assign(exports,require('./academy_external_provenance.cjs'));
Object.assign(exports,require('./academy_external_sync.cjs'));
// Institutional examination authoring and supervised student workflow.
Object.assign(exports,require('./academy_examinations.cjs'));
Object.assign(exports,require('./academy_exam_desk.cjs'));
Object.assign(exports,require('./academy_exam_directory_callable.cjs'));
Object.assign(exports,require('./academy_exam_question_bank_callable.cjs'));
// Institution-scoped program admission applications and capacity management.
Object.assign(exports,require('./academy_program_admissions.cjs'));

Object.assign(exports,require('./academy_lesson_studio.cjs')); // V6.41.3 institutional lesson operations

Object.assign(exports,require('./academy_competencies.cjs')); // V6.45 governed skills and formative mastery

Object.assign(exports,require('./academy_competency_background_callable.cjs')); // V6.48 opted-in cohort scans
Object.assign(exports,require('./academy_competency_cohort_gaps_background_callable.cjs')); // V6.52 whole-roster rubric gaps

Object.assign(exports,require('./academy_competency_evidence_cleanup_callable.cjs')); // V6.50 retention

Object.assign(exports,require('./academy_competency_malware_trigger.cjs')); // V6.51 fail-closed AV
Object.assign(exports,require('./academy_competency_reconcile_callable.cjs')); // V6.51 bounded storage reconciliation

Object.assign(exports,require('./academy_prerequisites.cjs')); // V6.53 institutional prerequisite policies
Object.assign(exports,require('./academy_prerequisite_background_callable.cjs')); // V6.55 opt-in scheduled cohort scans

Object.assign(exports,require('./academy_prerequisite_unlock_callable.cjs')); // V6.56 private unlock alerts

Object.assign(exports,require('./academy_curriculum_import.cjs')); // V6.57 reviewed curriculum import batches

Object.assign(exports,require('./academy_curriculum_import_background.cjs')); // V6.58 background import jobs

// V6.59 opt-in Document AI OCR and private three-way curriculum workspace sync.
Object.assign(exports,require('./academy_curriculum_ocr.cjs'));
Object.assign(exports,require('./academy_curriculum_workspace.cjs'));

// V6.60 large private curriculum snapshots and media in immutable Storage.
Object.assign(exports,require('./academy_curriculum_storage.cjs'));
// V6.60 opt-in scanned-book asynchronous batch OCR.
Object.assign(exports,require('./academy_curriculum_ocr_batch.cjs'));
// V6.60 backend continuation for already-uploaded, user-approved transfers.
Object.assign(exports,require('./academy_curriculum_storage_recovery.cjs'));

// V6.62 private student learning journal: enrolled student only, never official evidence.
Object.assign(exports,require('./academy_learning_hall_journal.cjs'));

// V6.63 governed learning-hall controls: approval, revision safety, audit.
Object.assign(exports,require('./academy_learning_hall_policy.cjs'));

// V6.64 gated, moderated student/teacher course discussions (not official evidence).
Object.assign(exports,require('./academy_learning_hall_discussion.cjs'));
Object.assign(exports,require('./academy_private_messages.cjs'));

// V6.64 external meeting schedule: provider URL only, no official attendance.
Object.assign(exports,require('./academy_learning_hall_sessions.cjs'));

// V6.64 opt-in source-only AI with confidential provider secret and quotas.
Object.assign(exports,require('./academy_learning_hall_assistant.cjs'));

// V6.65 institution-wide operational counts, admin only; never attendance evidence.
Object.assign(exports,require('./academy_learning_hall_insights.cjs'));

// V6.68 private playback checkpoints; not official completion or attendance.
Object.assign(exports,require('./academy_learning_hall_playback.cjs'));
// V6.75 bounded private cohort playback aggregates (non-official).
Object.assign(exports,require('./academy_learning_hall_cohort_analytics.cjs'));

// V6.83: admin-only retention preview and approved deletion; server-owned policy.
Object.assign(exports,require('./academy_learning_hall_retention_callable.cjs'));
// V6.88 server-verified offline entitlements; trusted media catalogue only.
Object.assign(exports,require('./academy_learning_hall_offline_entitlement_callable.cjs'));
// V6.91 foundational privileged identity and administration endpoints.
Object.assign(exports,require('./academy_foundation_admin.cjs'));
// V6.93 foundational release governance, integrations and operations monitoring.
Object.assign(exports,require('./academy_foundation_operations.cjs'));
// V6.94 authenticated user security controls and privacy preferences.
Object.assign(exports,require('./academy_foundation_security.cjs'));
// V6.95 foundational allowlisted configuration backups and guarded restore.
Object.assign(exports,require('./academy_foundation_backup.cjs'));
// V6.95 institutional privacy request lifecycle (no automatic destructive deletion).
Object.assign(exports,require('./academy_foundation_privacy.cjs'));
// V7.00 scoped account summary export and paginated self-audit.
Object.assign(exports,require('./academy_foundation_selfservice.cjs'));
Object.assign(exports,require('./academy_foundation_identity.cjs'));

Object.assign(exports,require("./knowledge_snapshot.cjs"));

Object.assign(exports,require("./knowledge_collaboration.cjs"));

Object.assign(exports,require("./knowledge_preferences.cjs"));

Object.assign(exports,require("./lab_institution.cjs"));

Object.assign(exports,require('./academy_participation_wallet_callable.cjs')); // V6.156

Object.assign(exports,require('./academy_recognition_catalog_callable.cjs')); // V6.158
Object.assign(exports,require('./academy_completion_certificate_callable.cjs')); // V6.159
Object.assign(exports,require('./academy_recognition_cleanup_callable.cjs')); // V6.159

Object.assign(exports,require('./academy_enterprise_report_callable.cjs')); // V6.167
Object.assign(exports,require('./academy_cross_course_recommendation_callable.cjs')); // V6.167
Object.assign(exports,require('./academy_discovery_callable.cjs')); // V6.168
Object.assign(exports,require('./academy_report_archive_callable.cjs')); // V6.168
Object.assign(exports,require('./academy_report_schedule_callable.cjs')); // V6.169
Object.assign(exports,require('./academy_report_retention_callable.cjs')); // V6.169

Object.assign(exports,require('./academy_report_trash_callable.cjs')); // V6.170
Object.assign(exports,require('./academy_report_alert_callable.cjs')); // V6.170
Object.assign(exports,require('./academy_recommendation_walk_callable.cjs')); // V6.170

Object.assign(exports,require('./academy_recommendation_saved_callable.cjs')); // V6.171
Object.assign(exports,require('./academy_recommendation_auto_callable.cjs')); // V6.171

Object.assign(exports,require('./academy_recommendation_archive_callable.cjs')); // V6.172

Object.assign(exports,require('./academy_assistant_control_callable.cjs'));
Object.assign(exports,require('./academy_certificate_signature_callable.cjs'));

Object.assign(exports,require("./academy_report_delegation_callable.cjs")); // V6.178

Object.assign(exports,require("./academy_operations_health_callable.cjs")); // V6.179

Object.assign(exports,require("./academy_backfill_cleanup_callable.cjs")); // V6.179

// V6.184 scoped and expiring permission to create (never restore) a policy backup.
Object.assign(exports,require('./academy_backup_write_grant_callable.cjs'));

// V6.185 bounded read-only academic structure integrity report.
Object.assign(exports,require("./institution_readiness_callable.cjs"));

Object.assign(exports,require("./institution_visual_profile_callable.cjs"));
Object.assign(exports,require('./academy_policy_restore_delegation/callable.cjs'));
