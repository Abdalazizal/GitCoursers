# مصفوفة التنقل (Navigation Matrix)

> مولَّدة من المصدر: كل موضع يبني شاشة داخل مسار أو محتوى (`builder: (_) => X(`، `=> X(`، `child: X(`، `return X(`) يُعدّ انتقالًا من الملف إلى الشاشة. القائمة الرئيسية نفسها (134 مدخلًا) موثقة في `SYSTEMS_COMPLETION_MATRIX.md`.

- ملفات تفتح شاشات: **89**، وشاشات تُفتح من مكان آخر: **185 / 200**.
- شاشات لا يبنيها أي ملف آخر بهذه الأنماط: **15** — كثير منها يُفتح عبر جدول توجيه أو مُنشئ ديناميكي أو مُضمَّن تبويبًا؛ الجدول الثاني يبيّن عدد الملفات التي تذكر اسمها.

## من يفتح ماذا

| الملف | عدد الشاشات | الشاشات |
|---|---|---|
| features/home/home_screen.dart | 34 | AcademyCompletionCertificateScreen، AcademyExamDeskScreen، AcademyParticipationWalletScreen، AcademyRecognitionScreen، AppInfoScreen، AppLockScreen… |
| features/administration/foundation_operations_console.dart | 25 | AcademyCompletionCertificateScreen، FoundationAssistantControlScreen، FoundationAssistantRetentionScreen، FoundationAwardApprovalScreen، FoundationBackfillCleanupScreen، FoundationBackupWriteGrantScreen… |
| features/academy/curriculum_studio_screen.dart | 11 | AcademyCloudGovernanceScreen، AcademyDepartmentsScreen، AcademyOfficialResultsScreen، AcademyPrerequisitesScreen، AcademyProgramAdmissionsScreen، CurriculumImportCenterScreen… |
| features/administration/foundation_recovery_operations_screen.dart | 11 | FoundationBundleAuditScreen، FoundationBundleCycleScreen، FoundationBundleMigrationScreen، FoundationBundleRehearsalScreen، FoundationBundleRetentionScreen، FoundationEnterpriseCycleScreen… |
| features/workspace/study_workspace.dart | 11 | AssessmentInsightsScreen، AssessmentScreen، BookPublishingStudio، CloudSyncScreen، ContentLinksScreen، LearningGraphScreen… |
| features/academy/academy_course_directory_screen.dart | 9 | AcademyCompetenciesScreen، AcademyCourseProgressScreen، AcademyLearningCompletionScreen، AcademyLessonDirectoryScreen، AcademyLessonStudioScreen، AcademyParticipationWalletScreen… |
| features/home/learner_dashboard_screen.dart | 8 | AssessmentInsightsScreen، DashboardSettingsStudio، LearningGraphScreen، PerformanceIndicatorsScreen، ProgressTrackingScreen، StudentActivityLogScreen… |
| features/academy/academy_competencies_screen.dart | 6 | AcademyCompetencyAssessmentScreen، AcademyCompetencyCohortRateScreen، AcademyCompetencyEvidenceScreen، AcademyCompetencyHistoryScreen، AcademyCriterionInsightsScreen، AcademyPrerequisitesScreen |
| features/administration/foundation_recovery_bundle_screen.dart | 6 | FoundationBundleAuditScreen، FoundationBundleCycleScreen، FoundationBundleMigrationScreen، FoundationBundleRetentionScreen، FoundationEnterpriseCycleScreen، FoundationPolicyHistoryArchiveScreen |
| features/knowledge/knowledge_studio_screen.dart | 6 | KnowledgeLocalDraftDirectoryScreen، KnowledgePendingOperationsScreen، KnowledgePreferencesSyncScreen، KnowledgePrivateDraftsScreen، KnowledgeSharedEditorScreen، LabWorkspaceScreen |
| features/academy/academy_learning_activity_screen.dart | 5 | AcademyLearningHallAssetsScreen، AcademyLearningHallJournalScreen، LearningHallAssistantScreen، LearningHallCommunityScreen، LearningHallStudentRightsScreen |
| features/academy/academy_lesson_studio_screen.dart | 5 | AcademyCourseProgressScreen، AcademyLessonAssetsScreen، AcademyPracticeQuizzesScreen، AcademyTrainingAssignmentsScreen، AcademyUnitLessonTransfersScreen |
| features/auth/auth_gate.dart | 5 | DelegatedPolicyBackupScreen، FoundationAdminScreen، FoundationEnterpriseReportScreen، FoundationMySecurityScreen، HomeScreen |
| features/home/catalog_insights_screen.dart | 5 | AcademicCalendarScreen، KnowledgeStudioScreen، LibraryStudioScreen، ProjectTrackerScreen، SectionContentScreen |
| features/academy/academy_cloud_governance_screen.dart | 4 | AcademyDepartmentEnterpriseScreen، AcademyLessonAssetsScreen، AcademyProgramAdmissionsScreen، AcademyUnitsManagementScreen |
| features/academy/academy_learning_completion_screen.dart | 4 | AcademyCohortCompletionReportScreen، AcademyCompletionCertificateScreen، AcademyCompletionReviewQueueScreen، AcademyLearningInboxScreen |
| features/academy/academy_lesson_directory_screen.dart | 4 | AcademyLearningActivityScreen، AcademyLessonAssetsScreen، AcademyPracticeQuizzesScreen، AcademyTrainingAssignmentsScreen |
| features/academy/assistant/assistant_hub_screen.dart | 4 | AcademyProgramAdmissionsScreen، FoundationAssistantControlScreen، KnowledgeStudioScreen، ObjectiveQuizScreen |
| features/home/home_resume_screen.dart | 4 | LearningGraphScreen، LocalFilesScreen، MediaStudio، StudyWorkspace |
| features/academy/academy_course_progress_screen.dart | 3 | AcademyCrossCourseRecommendationScreen، AcademyLearningActivityScreen، AcademyLearningCompletionScreen |
| features/academy/academy_units_management_screen.dart | 3 | AcademyUnitAvailabilityScreen، AcademyUnitLessonTransfersScreen، AcademyUnitReportScreen |
| features/academy/learning_hall_control_center_screen.dart | 3 | LearningHallCommunityScreen، LearningHallInsightsScreen، LearningHallRetentionScreen |
| features/academy/lesson_reading_screen.dart | 3 | AudioLessonScreen، KnowledgeStudioScreen، LessonAttachmentsScreen |
| features/administration/foundation_report_schedule_screen.dart | 3 | FoundationReportAlertsScreen، FoundationReportPolicyHistoryScreen، FoundationReportTrashScreen |
| app/app.dart | 2 | HomeScreen، SignInScreen |
| features/academy/academy_cross_course_recommendation_screen.dart | 2 | AcademyLearningDirectoryScreen، AcademyRecommendationWalkScreen |
| features/academy/academy_daily_schedule_screen.dart | 2 | AcademyAttendanceScreen، AcademyCalendarConnectScreen |
| features/academy/academy_departments_screen.dart | 2 | AcademyCloudGovernanceScreen، AcademyDepartmentOperationsScreen |
| features/academy/academy_official_results_screen.dart | 2 | AcademyExamDeskScreen، AcademyImportedCorrectionsScreen |
| features/academy/academy_participation_wallet_screen.dart | 2 | AcademyCompletionCertificateScreen، AcademyRecognitionScreen |
| features/academy/academy_program_admissions_screen.dart | 2 | AcademyCourseDirectoryScreen، AcademyProgramWeekScreen |
| features/academy/academy_recommendation_walk_screen.dart | 2 | AcademyRecommendationAutomationScreen، AcademySavedRecommendationsScreen |
| features/academy/curriculum_learning_path_screen.dart | 2 | LessonReadingScreen، ObjectiveQuizScreen |
| features/academy/media_viewing_history_screen.dart | 2 | LessonReadingScreen، MediaStudio |
| features/administration/foundation_admin_screen.dart | 2 | FoundationMySecurityScreen، FoundationOperationsConsole |
| features/administration/foundation_backup_write_grant_screen.dart | 2 | FoundationBackupGrantDirectoryScreen، FoundationBackupGrantHistoryScreen |
| features/administration/foundation_enterprise_report_screen.dart | 2 | FoundationOperationsHealthScreen، FoundationReportArchiveScreen |
| features/administration/foundation_policy_restore_delegation_screen.dart | 2 | FoundationPolicyRestoreDirectoryScreen، FoundationPolicyRestoreHistoryScreen |
| features/administration/foundation_report_archive_screen.dart | 2 | FoundationReportScheduleScreen، FoundationReportTrashScreen |
| features/administration/foundation_report_delegation_screen.dart | 2 | FoundationReportDelegationDirectoryScreen، FoundationReportDelegationHistoryScreen |
| features/calendar/academic_calendar_screen.dart | 2 | LocalFilesScreen، NotificationCenter |
| features/delivery/project_control_screen.dart | 2 | EnterprisePlanScreen، OfficialSystemOrderScreen |
| features/home/home_coach_screen.dart | 2 | HomeFocusScreen، StudyPlannerScreen |
| features/home/home_journey_screen.dart | 2 | HomeFocusScreen، HomeGoalsScreen |
| features/labs/lab_workspace_screen.dart | 2 | InstitutionLabScreen، PythonTraceScreen |
| features/settings/preferences_hub_screen.dart | 2 | DashboardSettingsStudio، FoundationMySecurityScreen |
| features/workspace/assessment_insights_screen.dart | 2 | AssessmentScreen، ObjectiveQuizScreen |
| app/appearance.dart | 1 | PerformanceDiagnosticsScreen |
| features/academy/academy_attendance_screen.dart | 1 | AcademyAttendanceInsightsScreen |
| features/academy/academy_calendar_connect_screen.dart | 1 | AcademyLearningInboxScreen |
| features/academy/academy_completion_review_queue_screen.dart | 1 | AcademyLearningCompletionScreen |
| features/academy/academy_department_enterprise_screen.dart | 1 | AcademyAttendanceScreen |
| features/academy/academy_learning_inbox_screen.dart | 1 | AcademyLearningDeliverySettingsScreen |
| features/academy/academy_saved_recommendations_screen.dart | 1 | AcademyRecommendationArchiveScreen |
| features/academy/academy_unit_report_screen.dart | 1 | AcademyUnitCohortRateScreen |
| features/academy/academy_week_control_screen.dart | 1 | AcademyDailyScheduleScreen |
| features/academy/learning_hall_study_guide_screen.dart | 1 | LessonReadingScreen |
| features/academy/lesson_attachments_hub_screen.dart | 1 | LessonAttachmentsScreen |
| features/academy/lesson_presentation_screen.dart | 1 | LessonReadingScreen |
| features/academy/offline_study_screen.dart | 1 | LessonReadingScreen |
| features/administration/delegated_policy_backup_screen.dart | 1 | DelegatedPolicyRestoreScreen |
| features/administration/delegated_policy_restore_screen.dart | 1 | FoundationPolicyRestoreHistoryScreen |
| features/administration/foundation_backup_grant_directory_screen.dart | 1 | FoundationBackupGrantHistoryScreen |
| features/administration/foundation_incidents_screen.dart | 1 | FoundationIncidentInboxScreen |
| features/administration/foundation_institution_policy_backup_screen.dart | 1 | FoundationPolicyRestoreDelegationScreen |
| features/administration/foundation_my_security_screen.dart | 1 | FoundationIdentityScreen |
| features/administration/foundation_policy_restore_directory_screen.dart | 1 | FoundationPolicyRestoreHistoryScreen |
| features/administration/foundation_recognition_security_screen.dart | 1 | FoundationAwardApprovalScreen |
| features/administration/foundation_recommendation_control_screen.dart | 1 | FoundationRecommendationHistoryScreen |
| features/administration/foundation_wallet_backfill_screen.dart | 1 | FoundationBackfillPlanScreen |
| features/assessments/academy_exam_desk_screen.dart | 1 | AcademyExamStudioScreen |
| features/assessments/academy_exam_studio_screen.dart | 1 | ExamQuestionBankScreen |
| features/assessments/objective_quiz_screen.dart | 1 | AcademyExamDeskScreen |
| features/community/community_hub_screen.dart | 1 | AcademyProgramAdmissionsScreen |
| features/enterprise/enterprise_workbench_screen.dart | 1 | EnterpriseFieldStudioScreen |
| features/home/home_alerts_screen.dart | 1 | StudyPlannerScreen |
| features/home/home_doctor_screen.dart | 1 | StudyWorkspace |
| features/home/home_module_screen.dart | 1 | LearnerDashboardScreen |
| features/home/section_content_screen.dart | 1 | AcademyExamDeskScreen |
| features/knowledge/knowledge_pending_operations_screen.dart | 1 | KnowledgeSharedEditorScreen |
| features/knowledge/knowledge_private_drafts_screen.dart | 1 | KnowledgeSharedEditorScreen |
| features/knowledge/widgets/document_table_picker.dart | 1 | DocumentTableWorkspace |
| features/knowledge/widgets/document_tools_dialog.dart | 1 | DocumentSectionsWorkspace |
| features/labs/network_link_lab_screen.dart | 1 | NetworkTopologyScreen |
| features/labs/widgets/reference_network_preview.dart | 1 | NetworkTopologyScreen |
| features/library/library_studio_screen.dart | 1 | LocalFilesScreen |
| features/settings/app_info_screen.dart | 1 | HomeDoctorScreen |
| features/workspace/book_publishing_studio.dart | 1 | BookReaderScreen |
| features/workspace/progress_dashboard_screen.dart | 1 | SpacedReviewScreen |

## شاشات لم يُعثر على مُنشئ مباشر لها

| الشاشة | الملف | ملفات تذكرها | في الاختبارات |
|---|---|---|---|
| AcademyLessonEditorScreen | features/academy/academy_lesson_studio_screen.dart | 0 | نعم |
| CurriculumStudioScreen | features/academy/curriculum_studio_screen.dart | 1 | نعم |
| EnterpriseWorkbenchScreen | features/enterprise/enterprise_workbench_screen.dart | 1 | نعم |
| HomeAlertsScreen | features/home/home_alerts_screen.dart | 1 | نعم |
| LearningHallControlCenterScreen | features/academy/learning_hall_control_center_screen.dart | 1 | نعم |
| LearningHallPdfReaderScreen | features/academy/learning_hall_pdf_reader_screen.dart | 1 | نعم |
| LearningHallPrivacyScreen | features/academy/learning_hall_privacy_screen.dart | 1 | نعم |
| LearningHallScreen | features/academy/learning_hall_screen.dart | 1 | نعم |
| LearningHallStudyGuideScreen | features/academy/learning_hall_study_guide_screen.dart | 1 | نعم |
| LessonAttachmentsHubScreen | features/academy/lesson_attachments_hub_screen.dart | 1 | نعم |
| LessonPresentationScreen | features/academy/lesson_presentation_screen.dart | 2 | نعم |
| MediaViewingHistoryScreen | features/academy/media_viewing_history_screen.dart | 2 | نعم |
| NetworkLinkLabScreen | features/labs/network_link_lab_screen.dart | 1 | نعم |
| OfflineStudyScreen | features/academy/offline_study_screen.dart | 2 | نعم |
| ScienceLabScreen | features/labs/science_lab_screen.dart | 2 | نعم |
