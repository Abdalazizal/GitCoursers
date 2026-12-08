# مصفوفة تدقيق الشاشات (Screen Audit Matrix)

> مولَّدة بواسطة `tool/audit/directive3_matrices.py` من المصدر ومن نتيجة `test/v6207_screen_smoke_test.dart` (`docs/execution/screen_smoke.json`).

- أصناف الشاشات العامة في `lib/features` و`lib/app`: **200**.
- شاشات بنتها اختبارات العرض الثلاثة: **193** (البقية تحتاج معاملات لا تُبنى آليًا مثل نموذج سجل أو مفتاح مؤسسة حقيقي، وتغطيها اختبارات خاصة بها أو اختبار الواجهة على الويب).
- شاشات خلف بوابة السحابة (`CloudRequired`/`InstitutionScoped`): **77** — بلا Firebase تشرح السبب بدل الانهيار.
- هاتف 360 · نص 130%: **193 / 193** سليمة بلا خطأ تخطيط أو استثناء.
- لوحي 1024 · داكن: **193 / 193** سليمة بلا خطأ تخطيط أو استثناء.
- هاتف · إتاحة: **193 / 193** سليمة بلا خطأ تخطيط أو استثناء أو ملاحظة إتاحة.
- هاتف · أكبر مكونات: **193 / 193** سليمة بلا خطأ تخطيط أو استثناء.

اختبار ضغط الأزرار (`test/v6207_screen_interaction_test.dart`): 193 / 193 شاشة بلا خطأ بعد ضغط 508 زرًا (حتى 10 أزرار ظاهرة في كل شاشة، مع إغلاق ما يفتحه كل زر)

الأعمدة: «ضغط الأزرار» عدد الأزرار التي ضُغطت والنتيجة · «حقول» حقول نص في ملف الشاشة · «منسدلة» كل أنواع القوائم المنسدلة · «أزرار» كل الأزرار · «حوارات محمية» حوارات عليها حارس التغييرات غير المحفوظة من إجمالي الحوارات · «ملاحظات» ما بقي من المراجعة الثابتة (`SCREEN_REVIEW.md`).

| الشاشة | الملف | بوابة سحابية | هاتف 360 · نص 130% | لوحي 1024 · داكن | هاتف · إتاحة | هاتف · أكبر مكونات | ضغط الأزرار | حقول | منسدلة | أزرار | حوارات محمية | ملاحظات |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| AppearanceScreen | app/appearance.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 3 | 0 | 19 | 0/3 | 0 |
| PerformanceDiagnosticsScreen | app/widgets/performance_diagnostics_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| AcademyAttendanceInsightsScreen | features/academy/academy_attendance_insights_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 4 | 0 | 5 | 0/0 | 0 |
| AcademyAttendanceScreen | features/academy/academy_attendance_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 5 | 0 | 14 | 0/0 | 0 |
| AcademyCalendarConnectScreen | features/academy/academy_calendar_connect_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 17 | 0/2 | 0 |
| AcademyCloudGovernanceScreen | features/academy/academy_cloud_governance_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 33 | 0 | 10 | 0/0 | 0 |
| AcademyCohortCompletionReportScreen | features/academy/academy_cohort_completion_report_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| AcademyCompetenciesScreen | features/academy/academy_competencies_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 3 | 0 | 32 | 1/6 | 0 |
| AcademyCompetencyAssessmentScreen | features/academy/academy_competency_assessment_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 7 | 0 | 16 | 1/4 | 0 |
| AcademyCompetencyCohortRateScreen | features/academy/academy_competency_cohort_rate_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 7 | 0/1 | 0 |
| AcademyCompetencyEvidenceScreen | features/academy/academy_competency_evidence_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 23 | 2/5 | 0 |
| AcademyCompetencyHistoryScreen | features/academy/academy_competency_history_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| AcademyCompletionCertificateScreen | features/academy/academy_completion_certificate_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 5 | 0 | 30 | 0/6 | 0 |
| AcademyCompletionReviewQueueScreen | features/academy/academy_completion_review_queue_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| AcademyCourseDirectoryScreen | features/academy/academy_course_directory_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 10 | 0/0 | 0 |
| AcademyCourseProgressScreen | features/academy/academy_course_progress_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 1 | 0 | 13 | 1/3 | 0 |
| AcademyCriterionInsightsScreen | features/academy/academy_criterion_insights_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 8 | 0 | 21 | 2/4 | 0 |
| AcademyCrossCourseRecommendationScreen | features/academy/academy_cross_course_recommendation_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 6 | 0/0 | 0 |
| AcademyDailyScheduleScreen | features/academy/academy_daily_schedule_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 21 | 0 | 49 | 6/14 | 0 |
| AcademyDepartmentEnterpriseScreen | features/academy/academy_department_enterprise_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 14 | 0 | 42 | 0/0 | 0 |
| AcademyDepartmentOperationsScreen | features/academy/academy_department_operations_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 4 | 0 | 15 | 0/5 | 0 |
| AcademyDepartmentsScreen | features/academy/academy_departments_screen.dart | — | سليم | سليم | سليم | سليم | 8 · سليم | 12 | 0 | 18 | 2/3 | 0 |
| AcademyImportedCorrectionsScreen | features/academy/academy_imported_corrections_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 9 | 0/2 | 0 |
| AcademyLearningActivityScreen | features/academy/academy_learning_activity_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 0 | 0 | 8 | 0/1 | 0 |
| AcademyLearningCompletionScreen | features/academy/academy_learning_completion_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 3 | 0 | 12 | 0/1 | 0 |
| AcademyLearningDeliverySettingsScreen | features/academy/academy_learning_delivery_settings_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 3 | 0/1 | 0 |
| AcademyLearningDirectoryScreen | features/academy/academy_learning_directory_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| AcademyLearningHallAssetsScreen | features/academy/academy_learning_hall_assets_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 0 | 0 | 5 | 0/1 | 0 |
| AcademyLearningHallJournalScreen | features/academy/academy_learning_hall_journal_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 5 | 0 | 8 | 1/2 | 0 |
| AcademyLearningInboxScreen | features/academy/academy_learning_inbox_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 6 | 0/0 | 0 |
| AcademyLessonAssetsScreen | features/academy/academy_lesson_assets_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 1 | 0 | 10 | 1/2 | 0 |
| AcademyLessonDirectoryScreen | features/academy/academy_lesson_directory_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 6 | 0/1 | 0 |
| AcademyLessonEditorScreen | features/academy/academy_lesson_studio_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 15 | 0 | 57 | 4/14 | 0 |
| AcademyLessonStudioScreen | features/academy/academy_lesson_studio_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 15 | 0 | 57 | 4/14 | 0 |
| AcademyOfficialResultsScreen | features/academy/academy_official_results_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 11 | 0 | 12 | 1/2 | 0 |
| AcademyParticipationWalletScreen | features/academy/academy_participation_wallet_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 5 | 0/0 | 0 |
| AcademyPracticeQuizzesScreen | features/academy/academy_practice_quizzes_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 6 | 0 | 21 | 1/5 | 0 |
| AcademyPrerequisitesScreen | features/academy/academy_prerequisites_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 11 | 0 | 72 | 5/20 | 0 |
| AcademyProgramAdmissionsScreen | features/academy/academy_program_admissions_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 4 | 0 | 36 | 2/8 | 0 |
| AcademyProgramWeekScreen | features/academy/academy_program_week_screen.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| AcademyRecognitionScreen | features/academy/academy_recognition_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 9 | 0/1 | 0 |
| AcademyRecommendationArchiveScreen | features/academy/academy_recommendation_archive_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| AcademyRecommendationAutomationScreen | features/academy/academy_recommendation_automation_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 1 | 0/0 | 0 |
| AcademyRecommendationWalkScreen | features/academy/academy_recommendation_walk_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/1 | 0 |
| AcademySavedRecommendationsScreen | features/academy/academy_saved_recommendations_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| AcademyTrainingAssignmentsScreen | features/academy/academy_training_assignments_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 19 | 1/5 | 0 |
| AcademyUnitAvailabilityScreen | features/academy/academy_unit_availability_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 4 | 0 | 9 | 1/2 | 0 |
| AcademyUnitCohortRateScreen | features/academy/academy_unit_cohort_rate_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 1 | 0 | 3 | 0/0 | 0 |
| AcademyUnitLessonTransfersScreen | features/academy/academy_unit_lesson_transfers_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 3 | 0 | 9 | 1/2 | 0 |
| AcademyUnitProofScreen | features/academy/academy_unit_proof_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 0 | 0 | 3 | 0/1 | 0 |
| AcademyUnitReportScreen | features/academy/academy_unit_report_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 4 | 0 | 5 | 0/0 | 0 |
| AcademyUnitsManagementScreen | features/academy/academy_units_management_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 8 | 0 | 18 | 2/4 | 0 |
| AcademyWeekControlScreen | features/academy/academy_week_control_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 13 | 0 | 23 | 2/7 | 0 |
| AssistantHubScreen | features/academy/assistant/assistant_hub_screen.dart | نعم | سليم | سليم | سليم | سليم | 2 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| AudioLessonScreen | features/academy/audio_lesson_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 1 | 0 | 5 | 0/0 | 0 |
| CurriculumImportCenterScreen | features/academy/curriculum_import_center_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 11 | 0 | 31 | 0/1 | 0 |
| CurriculumLearningPathScreen | features/academy/curriculum_learning_path_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 3 | 0/0 | 0 |
| CurriculumQualityScreen | features/academy/curriculum_quality_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 1 | 1 | 1 | 0/0 | 0 |
| CurriculumStudioScreen | features/academy/curriculum_studio_screen.dart | — | سليم | سليم | سليم | سليم | 7 · سليم | 34 | 12 | 89 | 2/19 | 0 |
| CurriculumWorkspaceSyncScreen | features/academy/curriculum_workspace_sync_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 1 | 0 | 9 | 0/0 | 0 |
| DomainOperationsScreen | features/academy/domain_operations_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 9 | 0 | 11 | 0/2 | 0 |
| LearningHallAssistantScreen | features/academy/learning_hall_assistant_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 2 | 0/0 | 0 |
| LearningHallCommunityScreen | features/academy/learning_hall_community_screen.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 7 | 0 | 21 | 0/0 | 0 |
| LearningHallControlCenterScreen | features/academy/learning_hall_control_center_screen.dart | — | سليم | سليم | سليم | سليم | 8 · سليم | 8 | 0 | 9 | 0/0 | 0 |
| LearningHallInsightsScreen | features/academy/learning_hall_insights_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 3 | 0 | 3 | 0/0 | 0 |
| LearningHallPdfReaderScreen | features/academy/learning_hall_pdf_reader_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 1 | 0 | 9 | 1/2 | 0 |
| LearningHallPrivacyScreen | features/academy/learning_hall_privacy_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 6 | 0/2 | 0 |
| LearningHallRetentionScreen | features/academy/learning_hall_retention_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 2 | 0 | 4 | 0/1 | 0 |
| LearningHallScreen | features/academy/learning_hall_screen.dart | — | سليم | سليم | سليم | سليم | 8 · سليم | 1 | 0 | 8 | 0/1 | 0 |
| LearningHallStudentRightsScreen | features/academy/learning_hall_student_rights_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 0 | 0 | 1 | 0/0 | 0 |
| LearningHallStudyGuideScreen | features/academy/learning_hall_study_guide_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 2 | 0 | 5 | 0/0 | 0 |
| LessonAttachmentsHubScreen | features/academy/lesson_attachments_hub_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 1 | 0/0 | 0 |
| LessonAttachmentsScreen | features/academy/lesson_attachments_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 3 | 1 | 12 | 2/5 | 0 |
| LessonPresentationScreen | features/academy/lesson_presentation_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 0 | 2 | 6 | 0/0 | 0 |
| LessonReadingScreen | features/academy/lesson_reading_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 1 | 0 | 22 | 0/5 | 0 |
| MediaViewingHistoryScreen | features/academy/media_viewing_history_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 9 | 0/2 | 0 |
| OfflineStudyScreen | features/academy/offline_study_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 12 | 0/3 | 0 |
| DelegatedPolicyBackupScreen | features/administration/delegated_policy_backup_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 3 | 0/0 | 0 |
| DelegatedPolicyRestoreScreen | features/administration/delegated_policy_restore_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 5 | 0/1 | 0 |
| FoundationAdminScreen | features/administration/foundation_admin_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 12 | 0/1 | 0 |
| FoundationAssistantControlScreen | features/administration/foundation_assistant_control_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 5 | 0/0 | 0 |
| FoundationAssistantRetentionScreen | features/administration/foundation_assistant_retention_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 4 | 0/1 | 0 |
| FoundationAwardApprovalScreen | features/administration/foundation_award_approval_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 7 | 0/0 | 0 |
| FoundationBackfillCleanupScreen | features/administration/foundation_backfill_cleanup_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 3 | 0/0 | 0 |
| FoundationBackfillPlanScreen | features/administration/foundation_backfill_plan_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 10 | 0/1 | 0 |
| FoundationBackupGrantDirectoryScreen | features/administration/foundation_backup_grant_directory_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 3 | 0/0 | 0 |
| FoundationBackupGrantHistoryScreen | features/administration/foundation_backup_grant_history_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| FoundationBackupWriteGrantScreen | features/administration/foundation_backup_write_grant_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 6 | 0/0 | 0 |
| FoundationBundleAuditScreen | features/administration/foundation_bundle_audit_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 5 | 0/0 | 0 |
| FoundationBundleCycleScreen | features/administration/foundation_bundle_cycle_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 5 | 0/0 | 0 |
| FoundationBundleMigrationScreen | features/administration/foundation_bundle_migration_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 3 | 0/0 | 0 |
| FoundationBundleRehearsalScreen | features/administration/foundation_bundle_rehearsal_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 2 | 0/0 | 0 |
| FoundationBundleRetentionScreen | features/administration/foundation_bundle_retention_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 2 | 0/0 | 0 |
| FoundationCalendarDeliveryMonitorScreen | features/administration/foundation_calendar_delivery_monitor_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 1 | 0/0 | 0 |
| FoundationCalendarPushPolicyScreen | features/administration/foundation_calendar_push_policy_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 3 | 0/0 | 0 |
| FoundationCertificateEmergencyScreen | features/administration/foundation_certificate_emergency_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| FoundationCertificateKeyRingScreen | features/administration/foundation_certificate_key_ring_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 6 | 0/1 | 0 |
| FoundationEnterpriseCycleScreen | features/administration/foundation_enterprise_cycle_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 5 | 0/0 | 0 |
| FoundationEnterpriseReportScreen | features/administration/foundation_enterprise_report_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 7 | 0/1 | 0 |
| FoundationIdentityScreen | features/administration/foundation_identity_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 1 | 0 | 9 | 0/2 | 0 |
| FoundationIncidentInboxScreen | features/administration/foundation_incident_inbox_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 8 | 0/2 | 0 |
| FoundationIncidentsScreen | features/administration/foundation_incidents_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 10 | 0 | 32 | 6/6 | 0 |
| FoundationInstitutionParticipationScreen | features/administration/foundation_institution_participation_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 4 | 0/0 | 0 |
| FoundationInstitutionPolicyBackupScreen | features/administration/foundation_institution_policy_backup_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 10 | 0/1 | 0 |
| FoundationInstitutionReadinessScreen | features/administration/foundation_institution_readiness_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 1 | 0/0 | 0 |
| FoundationLearningDeliveryScreen | features/administration/foundation_learning_delivery_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 3 | 0/0 | 0 |
| FoundationMySecurityScreen | features/administration/foundation_my_security_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 17 | 1/6 | 0 |
| FoundationOperationsConsole | features/administration/foundation_operations_console.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 9 | 0 | 24 | 3/6 | 0 |
| FoundationOperationsHealthScreen | features/administration/foundation_operations_health_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| FoundationPolicyHistoryArchiveScreen | features/administration/foundation_policy_history_archive_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 5 | 0/0 | 0 |
| FoundationPolicyRestoreDelegationScreen | features/administration/foundation_policy_restore_delegation_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 8 | 0/1 | 0 |
| FoundationPolicyRestoreDirectoryScreen | features/administration/foundation_policy_restore_directory_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 3 | 0/0 | 0 |
| FoundationPolicyRestoreHistoryScreen | features/administration/foundation_policy_restore_history_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 2 | 0/0 | 0 |
| FoundationRecognitionCatalogScreen | features/administration/foundation_recognition_catalog_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 4 | 0 | 17 | 0/2 | 0 |
| FoundationRecognitionSecurityScreen | features/administration/foundation_recognition_security_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 8 | 0 | 13 | 0/2 | 0 |
| FoundationRecommendationControlScreen | features/administration/foundation_recommendation_control_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 5 | 0/0 | 0 |
| FoundationRecommendationHistoryScreen | features/administration/foundation_recommendation_history_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| FoundationRecoveryBundleScreen | features/administration/foundation_recovery_bundle_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 11 | 0/0 | 0 |
| FoundationRecoveryCycleScreen | features/administration/foundation_recovery_cycle_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 4 | 0/0 | 0 |
| FoundationRecoveryInventoryScreen | features/administration/foundation_recovery_inventory_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 3 | 0/0 | 0 |
| FoundationRecoveryOperationsScreen | features/administration/foundation_recovery_operations_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 1 | 0 | 12 | 0/0 | 0 |
| FoundationRecoveryReplicaScreen | features/administration/foundation_recovery_replica_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 2 | 0 | 4 | 0/0 | 0 |
| FoundationReportAlertsScreen | features/administration/foundation_report_alerts_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| FoundationReportArchiveScreen | features/administration/foundation_report_archive_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 7 | 0/0 | 0 |
| FoundationReportDelegationDirectoryScreen | features/administration/foundation_report_delegation_directory_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| FoundationReportDelegationHistoryScreen | features/administration/foundation_report_delegation_history_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| FoundationReportDelegationScreen | features/administration/foundation_report_delegation_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 6 | 0/0 | 0 |
| FoundationReportPolicyHistoryScreen | features/administration/foundation_report_policy_history_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| FoundationReportScheduleScreen | features/administration/foundation_report_schedule_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 5 | 0/0 | 0 |
| FoundationReportTrashScreen | features/administration/foundation_report_trash_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| FoundationWalletAuditJobScreen | features/administration/foundation_wallet_audit_job_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 17 | 0/1 | 0 |
| FoundationWalletBackfillScreen | features/administration/foundation_wallet_backfill_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 12 | 0/1 | 0 |
| FoundationWalletReconciliationScreen | features/administration/foundation_wallet_reconciliation_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 4 | 0/1 | 0 |
| AcademyExamDeskScreen | features/assessments/academy_exam_desk_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 6 | 0 | 7 | 0/1 | 0 |
| AcademyExamStudioScreen | features/assessments/academy_exam_studio_screen.dart | — | — | — | — | — | — | 1 | 0 | 17 | 0/1 | 0 |
| ExamQuestionBankScreen | features/assessments/exam_question_bank_screen.dart | — | — | — | — | — | — | 1 | 0 | 16 | 0/4 | 0 |
| ObjectiveQuizScreen | features/assessments/objective_quiz_screen.dart | — | سليم | سليم | سليم | سليم | 9 · سليم | 8 | 9 | 29 | 2/6 | 0 |
| SignInScreen | features/auth/auth_gate.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 2 | 0 | 18 | 0/0 | 0 |
| AcademicCalendarScreen | features/calendar/academic_calendar_screen.dart | — | سليم | سليم | سليم | سليم | 10 · سليم | 5 | 1 | 35 | 2/5 | 0 |
| CommunityHubScreen | features/community/community_hub_screen.dart | نعم | سليم | سليم | سليم | سليم | 2 · سليم | 0 | 0 | 3 | 0/0 | 0 |
| PrivateMessagesScreen | features/community/private_messages_screen.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 4 | 0 | 9 | 0/1 | 0 |
| EnterprisePlanScreen | features/delivery/enterprise_plan_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 2 | 4 | 6 | 0/2 | 0 |
| OfficialSystemOrderScreen | features/delivery/official_system_order_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 0 | 0/0 | 0 |
| ProjectControlScreen | features/delivery/project_control_screen.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 2 | 4 | 11 | 0/4 | 0 |
| EnterpriseFieldStudioScreen | features/enterprise/enterprise_field_studio_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 2 | 1 | 8 | 2/2 | 0 |
| EnterprisePortfolioScreen | features/enterprise/enterprise_portfolio_screen.dart | — | سليم | سليم | سليم | سليم | 0 · سليم | 6 | 2 | 8 | 1/2 | 0 |
| EnterpriseWorkbenchScreen | features/enterprise/enterprise_workbench_screen.dart | — | سليم | سليم | سليم | سليم | 7 · سليم | 5 | 1 | 15 | 2/4 | 0 |
| CatalogInsightsScreen | features/home/catalog_insights_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 1 | 1 | 2 | 0/0 | 0 |
| CatalogManagerScreen | features/home/catalog_manager_screen.dart | — | سليم | سليم | سليم | سليم | 8 · سليم | 6 | 7 | 18 | 3/7 | 0 |
| HomeAlertsScreen | features/home/home_alerts_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 0 | 0 | 5 | 0/1 | 0 |
| HomeCoachScreen | features/home/home_coach_screen.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 2 | 0 | 9 | 0/2 | 0 |
| HomeDoctorScreen | features/home/home_doctor_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 1 | 0 | 3 | 0/0 | 0 |
| HomeFocusScreen | features/home/home_focus_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 3 | 1 | 14 | 1/3 | 0 |
| HomeGoalsScreen | features/home/home_goals_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 3 | 4 | 8 | 1/2 | 0 |
| HomeJourneyScreen | features/home/home_journey_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 3 | 8 | 24 | 1/7 | 0 |
| HomeLayoutEditorScreen | features/home/home_layout_editor_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 15 | 1 | 122 | 8/34 | 0 |
| HomeModuleScreen | features/home/home_module_screen.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 7 | 5 | 110 | 5/21 | 0 |
| HomeResumeScreen | features/home/home_resume_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 3 | 2 | 7 | 1/2 | 0 |
| HomeScreen | features/home/home_screen.dart | — | سليم | سليم | سليم | سليم | 10 · سليم | 2 | 0 | 28 | 1/3 | 0 |
| LearnerDashboardScreen | features/home/learner_dashboard_screen.dart | — | سليم | سليم | سليم | سليم | 10 · سليم | 1 | 4 | 28 | 0/5 | 0 |
| PerformanceIndicatorsScreen | features/home/performance_indicators_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 0 | 0 | 20 | 0/0 | 0 |
| ProgressTrackingScreen | features/home/progress_tracking_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 0 | 0 | 8 | 0/1 | 0 |
| SectionContentScreen | features/home/section_content_screen.dart | — | سليم | سليم | سليم | سليم | 10 · سليم | 7 | 4 | 29 | 3/6 | 0 |
| DashboardSettingsStudio | features/home/widgets/dashboard_settings_studio.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 2 | 0 | 5 | 0/0 | 0 |
| StudentCustomizationStudio | features/home/widgets/student_customization_studio.dart | — | سليم | سليم | سليم | سليم | 10 · سليم | 1 | 1 | 30 | 1/3 | 0 |
| StudentActivityLogScreen | features/home/widgets/student_recent_activity.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 1 | 2 | 4 | 0/0 | 0 |
| KnowledgeLocalDraftDirectoryScreen | features/knowledge/knowledge_local_draft_directory_screen.dart | — | — | — | — | — | — | 1 | 0 | 4 | 0/1 | 0 |
| KnowledgePendingOperationsScreen | features/knowledge/knowledge_pending_operations_screen.dart | — | — | — | — | — | — | 1 | 0 | 5 | 0/1 | 0 |
| KnowledgePreferencesSyncScreen | features/knowledge/knowledge_preferences_sync_screen.dart | نعم | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| KnowledgePrivateDraftsScreen | features/knowledge/knowledge_private_drafts_screen.dart | — | — | — | — | — | — | 1 | 0 | 6 | 0/1 | 0 |
| KnowledgeSharedEditorScreen | features/knowledge/knowledge_shared_editor_screen.dart | — | — | — | — | — | — | 2 | 0 | 32 | 0/10 | 0 |
| KnowledgeStudioScreen | features/knowledge/knowledge_studio_screen.dart | — | سليم | سليم | سليم | سليم | 10 · سليم | 14 | 11 | 148 | 9/60 | 0 |
| DocumentSectionsWorkspace | features/knowledge/widgets/document_sections_workspace.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 12 | 0/1 | 0 |
| DocumentTableWorkspace | features/knowledge/widgets/document_table_workspace.dart | — | — | — | — | — | — | 1 | 0 | 24 | 0/6 | 0 |
| InstitutionLabScreen | features/labs/institution_lab_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 1 | 0 | 30 | 0/7 | 0 |
| LabWorkspaceScreen | features/labs/lab_workspace_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 3 | 1 | 14 | 0/2 | 0 |
| NetworkLinkLabScreen | features/labs/network_link_lab_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 5 | 0/1 | 0 |
| NetworkTopologyScreen | features/labs/network_topology_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 5 | 5 | 4 | 0/0 | 0 |
| PythonTraceScreen | features/labs/python_trace_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 1 | 0 | 3 | 0/0 | 0 |
| ScienceLabScreen | features/labs/science_lab_screen.dart | — | سليم | سليم | سليم | سليم | 3 · سليم | 0 | 1 | 8 | 0/1 | 0 |
| ContentLinksScreen | features/learning/content_links_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 3 | 3 | 0/1 | 0 |
| LearningGraphScreen | features/learning/learning_graph_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 6 | 6 | 19 | 1/5 | 0 |
| LibraryStudioScreen | features/library/library_studio_screen.dart | — | سليم | سليم | سليم | سليم | 7 · سليم | 12 | 3 | 27 | 3/6 | 0 |
| LocalFilesScreen | features/library/local_files_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 1 | 0 | 2 | 0/0 | 0 |
| NotificationCenter | features/notifications/notification_center.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 3 | 0 | 4 | 1/1 | 0 |
| ProjectTrackerScreen | features/projects/project_tracker_screen.dart | — | سليم | سليم | سليم | سليم | 7 · سليم | 20 | 4 | 32 | 8/8 | 0 |
| AppLockScreen | features/security/app_lock_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 0 | 0/0 | 0 |
| AppInfoScreen | features/settings/app_info_screen.dart | — | سليم | سليم | سليم | سليم | 2 · سليم | 0 | 0 | 3 | 0/0 | 0 |
| PreferencesHubScreen | features/settings/preferences_hub_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 0 | 0/0 | 0 |
| AssessmentInsightsScreen | features/workspace/assessment_insights_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 8 | 0/2 | 0 |
| AssessmentScreen | features/workspace/assessment_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 4 | 0/0 | 0 |
| BookPublishingStudio | features/workspace/book_publishing_studio.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 5 | 1 | 10 | 1/1 | 0 |
| BookReaderScreen | features/workspace/book_reader_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 0 | 3 | 0/0 | 0 |
| CloudSyncScreen | features/workspace/cloud_sync_screen.dart | — | سليم | سليم | سليم | سليم | 1 · سليم | 0 | 1 | 11 | 0/3 | 0 |
| MediaStudio | features/workspace/media_studio.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 7 | 1 | 23 | 1/5 | 0 |
| ProgressDashboardScreen | features/workspace/progress_dashboard_screen.dart | — | سليم | سليم | سليم | سليم | 4 · سليم | 0 | 0 | 2 | 0/0 | 0 |
| SpacedReviewScreen | features/workspace/spaced_review_screen.dart | — | سليم | سليم | سليم | سليم | 5 · سليم | 5 | 0 | 11 | 1/2 | 0 |
| StudyPlannerScreen | features/workspace/study_planner_screen.dart | — | سليم | سليم | سليم | سليم | 9 · سليم | 10 | 3 | 18 | 3/4 | 0 |
| StudyWorkspace | features/workspace/study_workspace.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 9 | 1 | 45 | 3/11 | 0 |
| UnifiedProgressScreen | features/workspace/unified_progress_screen.dart | — | سليم | سليم | سليم | سليم | 6 · سليم | 0 | 0 | 2 | 0/0 | 0 |
