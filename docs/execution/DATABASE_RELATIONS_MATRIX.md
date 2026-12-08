# مصفوفة قواعد البيانات والعلاقات
> مولَّد آليًا من المصدر بواسطة `tool/audit/generate_matrices.py` عند الإيداع `e4adb3e`. أعد تشغيله بعد أي تعديل.

## Firestore

- عدد مسارات `match` في `firestore.rules`: **249**، وأسماء المجموعات المميزة: **35**.
- مسارات `storage.rules`: **6**.
- عزل المؤسسات: معظم البيانات تحت `institutions/{institutionId}/…`، والقواعد تقارن `institutionId` في رمز المستخدم بالمسار.
- اختبارات القواعد على المحاكي: انظر `TEST_RESULTS.md`.

| المجموعة | مرات ظهورها في مسارات القواعد |
|---|---|
| institutions | 206 |
| users | 6 |
| history | 5 |
| academy_calendar_device_bindings | 1 |
| academy_calendar_oauth_pending | 1 |
| academy_calendar_push_jobs | 1 |
| academy_competency_missing_file_audit | 1 |
| academy_competency_orphan_audit | 1 |
| academy_competency_reconciliation | 1 |
| academy_recommendation_worker_control | 1 |
| academy_report_scheduler_control | 1 |
| academy_report_schedules | 1 |
| applications | 1 |
| audit | 1 |
| cohort_request_audit | 1 |
| cohort_requests | 1 |
| comments | 1 |
| databases | 1 |
| edit_receipts | 1 |
| foundation_incident_notifications | 1 |
| foundation_incidents | 1 |
| foundation_policies | 1 |
| foundation_wallet_automation | 1 |
| institution_labs | 1 |
| institution_private_visual_profiles | 1 |
| items | 1 |
| knowledge_collaboration | 1 |
| knowledge_private_preferences | 1 |
| knowledge_private_share_drafts | 1 |
| knowledge_private_snapshots | 1 |
| lab_private_templates | 1 |
| messages | 1 |
| presence | 1 |
| private_drafts | 1 |
| shca_recovery_staging | 1 |

### مسارات Storage
| المسار |
|---|
| /b/ |
| /studio_media/ |
| /academy_curriculum_sync/ |
| /academy_curriculum_sync/ |
| /academy_lesson_assets/ |
| /academy_competency_evidence/ |

## التخزين المحلي (Hive عبر `LocalStore`)

- مفاتيح معرّفة كثوابت في `lib/core`: **88**.
- الكتابة عبر `writeRecordsBatch` بمقارنة القيمة المتوقعة (compare-and-set)، مع سجل استرداد للمعاملات (`BatchRecoveryJournal`).
- مفاتيح أقسام القائمة العامة: `section_content_<section>_<item>`، وسجل عملياتها `section_content_log_…`، وفلاترها المحفوظة `section_content_filters_…`.

| المفتاح | الثابت | الملف |
|---|---|---|
| __shca_local_batch_recovery_v1__ | key | core/storage/batch_recovery_journal.dart |
| academic_calendar_events_v1 | key | core/calendar/academic_calendar.dart |
| academy_curriculum_import_audit_v657 | auditKey | core/academy/curriculum_import_governance.dart |
| academy_curriculum_nodes_v1 | nodesKey | core/academy/academy_curriculum.dart |
| academy_curriculum_revisions_v1 | key | core/academy/curriculum_revisions.dart |
| academy_department_operations_revisions_v1 | revisionsKey | core/academy/academy_department_operations.dart |
| academy_department_operations_v1 | key | core/academy/academy_department_operations.dart |
| academy_learning_hall_selfcheck_v663 | key | core/academy/learning_hall_self_check.dart |
| academy_lesson_attachments_v1 | key | core/academy/lesson_attachments.dart |
| academy_lesson_reading_v1 | key | core/academy/lesson_reading.dart |
| academy_lesson_video_observations_v661 | key | core/academy/learning_hall_video_observation.dart |
| academy_media_viewing_history_v1 | key | core/academy/media_viewing_history.dart |
| academy_offline_study_packs_v1 | key | core/academy/offline_study_packs.dart |
| academy_prerequisite_links_v1 | linksKey | core/academy/academy_curriculum.dart |
| academy_studio_section_prefs_v1 | key | core/academy/studio_section_prefs.dart |
| app_lock_settings_v1 | key | core/security/app_lock.dart |
| audio_listening_v1 | storageKey | core/academy/audio_listening.dart |
| calendar_view_preferences_v403 | key | core/calendar/calendar_view_preferences.dart |
| catalog_edit_history_v6205 | key | core/catalog/catalog_edit_history.dart |
| catalog_extension_v369_applied | markerKey | core/catalog/enterprise_catalog_expansion.dart |
| catalog_nav_preferences_v359 | key | core/catalog/catalog_preferences.dart |
| catalog_sections_v1 | key | core/catalog/section_repository.dart |
| code_snippet_meta_v1 | key | core/knowledge/code_snippet_meta.dart |
| code_snippets_view_v1 | viewKey | core/knowledge/code_snippets.dart |
| enterprise_acceptance_history_v1 | historyKey | core/delivery/acceptance_record.dart |
| enterprise_acceptance_v1 | key | core/delivery/acceptance_record.dart |
| enterprise_requirement_evidence_v369 | key | core/enterprise/requirement_tracker.dart |
| home_action_events_v1 | key | core/home/home_event_log.dart |
| home_alert_snoozes_v1 | key | core/home/home_alerts.dart |
| home_daily_journeys_v1 | key | core/home/home_journey.dart |
| home_device_identity_v1 | key | core/home/home_device_identity.dart |
| home_focus_active_v1 | activeKey | core/home/home_focus.dart |
| home_focus_history_v1 | historyKey | core/home/home_focus.dart |
| home_hub_settings_v1 | settingsKey | core/home/home_hub.dart |
| home_learning_goals_v1 | key | core/home/home_goals.dart |
| home_resume_points_v1 | key | core/home/home_resume.dart |
| home_theme_snapshot_v1 | key | core/home/home_theme_backup.dart |
| knowledge_documents_autosync_v1 | key | core/knowledge/knowledge_document_sync_coordinator.dart |
| knowledge_documents_v1 | key | core/knowledge/knowledge_studio.dart |
| knowledge_editor_drafts_v1 | key | core/knowledge/knowledge_editor_drafts.dart |
| knowledge_editor_label_v1 | key | core/knowledge/knowledge_versions.dart |
| knowledge_folder_views_v1 | key | core/knowledge/knowledge_folder_policy.dart |
| knowledge_local_share_drafts_v1 | key | core/knowledge/local_share_draft/vault.dart |
| knowledge_preferences_autosync_v1 | key | core/knowledge/knowledge_preferences_coordinator.dart |
| knowledge_saved_searches_v1 | savedKey | core/knowledge/knowledge_search.dart |
| knowledge_share_pending_operations_v1 | key | core/knowledge/share_pending_operations.dart |
| knowledge_templates_v1 | key | core/knowledge/knowledge_templates.dart |
| knowledge_templates_view_v1 | viewKey | core/knowledge/knowledge_templates.dart |
| labs_attempts_v1 | attemptsKey | core/labs/lab_workflow.dart |
| labs_challenge_progress_v1 | progressKey | core/labs/lab_challenges.dart |
| labs_challenges_v1 | key | core/labs/lab_practice.dart |
| labs_plans_v1 | key | core/labs/lab_practice.dart |
| labs_solutions_backups_v1 | backupKey | core/labs/code_solutions.dart |
| labs_solutions_v1 | key | core/labs/code_solutions.dart |
| labs_submissions_v1 | submissionsKey | core/labs/lab_workflow.dart |
| labs_terminal_logs_v1 | key | core/labs/terminal_log.dart |
| learner_dashboard_layout_v1 | key | core/home/dashboard_layout.dart |
| learning_hall_pdf_notes_v662 | key | core/academy/learning_hall_pdf_notes.dart |
| lesson_presentation_activity_v1 | key | core/academy/presentation_activities.dart |
| library_annotations_v1 | annotationsKey | core/library/library_catalog.dart |
| library_catalog_items_v1 | itemsKey | core/library/library_catalog.dart |
| library_local_files_v1 | libraryKey | core/calendar/calendar_attachments.dart |
| objective_question_bank_v1 | questionsKey | core/assessments/objective_quiz.dart |
| objective_quiz_attempts_v1 | attemptsKey | core/assessments/objective_quiz.dart |
| objective_quiz_policy_v1 | key | core/assessments/quiz_session.dart |
| objective_quiz_session_v1 | key | core/assessments/quiz_session.dart |
| progress_completion_rules_v1 | ruleKey | core/learning/progress_tracking.dart |
| progress_tracking_weights_v1 | weightKey | core/learning/progress_tracking.dart |
| project_control_history_v1 | historyKey | core/delivery/project_board.dart |
| project_control_v1 | key | core/delivery/project_board.dart |
| project_tracker_projects_v1 | projectsKey | core/projects/project_tracker.dart |
| project_tracker_tasks_v1 | tasksKey | core/projects/project_tracker.dart |
| science_lab_experiments_v1 | key | core/labs/science_models.dart |
| section_view_preferences_v1 | key | core/catalog/section_view_preferences.dart |
| stage3_assessment_history | historyKey | core/learning/assessment_engine.dart |
| stage3_content_links | key | core/learning/content_links.dart |
| stage3_dashboard_settings | key | core/home/dashboard_settings.dart |
| stage3_dashboard_settings | settingsKey | core/learning/progress_dashboard.dart |
| stage3_dashboard_shortcuts | key | core/home/dashboard_shortcuts.dart |
| stage3_learning_graph | key | core/learning/learning_graph.dart |
| stage3_lesson_progress | key | core/learning/lesson_progress.dart |
| stage3_planner_sessions | sessionsKey | core/learning/study_planner.dart |
| stage3_planner_settings | settingsKey | core/learning/study_planner.dart |
| stage3_spaced_review | key | core/learning/spaced_review.dart |
| stage3_spaced_review_policy_v371 | key | core/learning/review_policy.dart |
| stage3_study_plan | key | core/learning/study_plan.dart |
| student_dashboard_visual_v399 | key | core/home/student_visual_settings.dart |
| studio_media_library_v1 | storageKey | core/home/studio_media_library.dart |
