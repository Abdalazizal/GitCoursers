# مصفوفة تغطية التصميم
> مولَّد آليًا من المصدر بواسطة `tool/audit/generate_matrices.py` عند الإيداع `31813ab`. أعد تشغيله بعد أي تعديل.

- شاشات تستخدم مكونًا واحدًا على الأقل من نظام التصميم المشترك: **95 من 205**.
- شاشات فيها ألوان ثابتة `Color(0x…)`: **13**، وهي لا تتبع إعدادات المظهر ما لم تكن ألوان علامة أو معاينة مقصودة.
- المحرك المركزي للمظهر: `lib/app/appearance.dart` (`Appearance.theme`) مع `InstitutionVisualTheme` و`HorizonThemeExtension`.
- الوضع الليلي والنهاري واتجاه RTL مطبّقان على مستوى `MaterialApp`.

## الشاشات ذات الألوان الثابتة

| الشاشة | الملف | عدد الألوان الثابتة |
|---|---|---|
| StudentCustomizationStudio | features/home/widgets/student_customization_studio.dart | 28 |
| AppearanceScreen | app/appearance.dart | 12 |
| AcademyDailyScheduleScreen | features/academy/academy_daily_schedule_screen.dart | 9 |
| AcademicCalendarScreen | features/calendar/academic_calendar_screen.dart | 6 |
| AcademyCompetenciesScreen | features/academy/academy_competencies_screen.dart | 3 |
| AcademyPrerequisitesScreen | features/academy/academy_prerequisites_screen.dart | 3 |
| LearnerDashboardScreen | features/home/learner_dashboard_screen.dart | 3 |
| LibraryStudioScreen | features/library/library_studio_screen.dart | 3 |
| AcademyCompetencyAssessmentScreen | features/academy/academy_competency_assessment_screen.dart | 2 |
| AcademyCompetencyCohortRateScreen | features/academy/academy_competency_cohort_rate_screen.dart | 2 |
| AcademyCompetencyEvidenceScreen | features/academy/academy_competency_evidence_screen.dart | 2 |
| AcademyCompetencyHistoryScreen | features/academy/academy_competency_history_screen.dart | 2 |
| AcademyProgramWeekScreen | features/academy/academy_program_week_screen.dart | 1 |

## استخدام مكونات النظام لكل شاشة

| الشاشة | المكونات المشتركة المستخدمة |
|---|---|
| AcademicCalendarScreen | HorizonPanel، AcademySelectField |
| AcademyAttendanceInsightsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyAttendanceScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyCalendarConnectScreen | — |
| AcademyCloudGovernanceScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyCohortCompletionReportScreen | HorizonPanel |
| AcademyCompetenciesScreen | — |
| AcademyCompetencyAssessmentScreen | — |
| AcademyCompetencyCohortRateScreen | — |
| AcademyCompetencyEvidenceScreen | — |
| AcademyCompetencyHistoryScreen | — |
| AcademyCompletionCertificateScreen | — |
| AcademyCompletionReviewQueueScreen | HorizonPanel |
| AcademyCourseDirectoryScreen | HorizonPanel |
| AcademyCourseProgressScreen | HorizonPanel |
| AcademyCriterionInsightsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyCrossCourseRecommendationScreen | — |
| AcademyDailyScheduleScreen | — |
| AcademyDepartmentEnterpriseScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyDepartmentOperationsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyDepartmentsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyExamDeskScreen | — |
| AcademyExamStudioScreen | — |
| AcademyImportedCorrectionsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyLearningActivityScreen | HorizonPanel |
| AcademyLearningCompletionScreen | HorizonPanel |
| AcademyLearningDeliverySettingsScreen | — |
| AcademyLearningDirectoryScreen | — |
| AcademyLearningHallAssetsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyLearningHallJournalScreen | — |
| AcademyLearningInboxScreen | — |
| AcademyLessonAssetsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyLessonDirectoryScreen | HorizonPanel |
| AcademyLessonEditorScreen | — |
| AcademyLessonStudioScreen | — |
| AcademyOfficialResultsScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyParticipationWalletScreen | — |
| AcademyPracticeQuizzesScreen | HorizonPanel |
| AcademyPrerequisitesScreen | — |
| AcademyProgramAdmissionsScreen | HorizonPanel |
| AcademyProgramWeekScreen | AcademySnowScope/InstitutionVisualTheme |
| AcademyRecognitionScreen | — |
| AcademyRecommendationArchiveScreen | — |
| AcademyRecommendationAutomationScreen | — |
| AcademyRecommendationWalkScreen | — |
| AcademySavedRecommendationsScreen | — |
| AcademyTrainingAssignmentsScreen | HorizonPanel |
| AcademyUnitAvailabilityScreen | — |
| AcademyUnitCohortRateScreen | — |
| AcademyUnitLessonTransfersScreen | — |
| AcademyUnitProofScreen | — |
| AcademyUnitReportScreen | — |
| AcademyUnitsManagementScreen | — |
| AcademyWeekControlScreen | — |
| AppInfoScreen | — |
| AppLockScreen | — |
| AppearanceScreen | AcademySnowScope/InstitutionVisualTheme |
| AssessmentInsightsScreen | HorizonPanel، HorizonSectionHeader، HorizonEmptyState |
| AssessmentScreen | HorizonPanel، HorizonSectionHeader، HorizonEmptyState |
| AssistantHubScreen | HorizonPanel |
| AudioLessonScreen | HorizonPanel، AcademySnowScope/InstitutionVisualTheme |
| BookPublishingStudio | HorizonPanel، AcademySelectField |
| BookReaderScreen | HorizonPanel |
| CatalogInsightsScreen | HorizonPanel، AcademySelectField، HorizonEmptyState |
| CatalogManagerScreen | HorizonPanel، AcademySelectField |
| CloudSyncScreen | HorizonPanel، AcademySelectField |
| CommunityHubScreen | HorizonPanel |
| ComponentStudio | HorizonPanel، HorizonSectionHeader |
| ContentLinksScreen | AcademySelectField |
| CurriculumImportCenterScreen | AcademySnowScope/InstitutionVisualTheme |
| CurriculumLearningPathScreen | HorizonPanel، AcademySnowScope/InstitutionVisualTheme |
| CurriculumQualityScreen | HorizonPanel، AcademySelectField، AcademySnowScope/InstitutionVisualTheme، HorizonEmptyState |
| CurriculumStudioScreen | HorizonPanel، AcademySelectField، AcademySnowScope/InstitutionVisualTheme |
| CurriculumWorkspaceSyncScreen | AcademySnowScope/InstitutionVisualTheme |
| DashboardSettingsStudio | — |
| DelegatedPolicyBackupScreen | — |
| DelegatedPolicyRestoreScreen | — |
| DocumentSectionsWorkspace | — |
| DocumentTableWorkspace | — |
| DomainOperationsScreen | AcademySnowScope/InstitutionVisualTheme |
| EnterpriseFieldStudioScreen | HorizonPanel، AcademySelectField |
| EnterprisePlanScreen | HorizonPanel، AcademySelectField |
| EnterprisePortfolioScreen | HorizonPanel، AcademySelectField |
| EnterpriseWorkbenchScreen | HorizonPanel، AcademySelectField |
| ExamQuestionBankScreen | — |
| FoundationAdminScreen | — |
| FoundationAssistantControlScreen | — |
| FoundationAssistantRetentionScreen | — |
| FoundationAwardApprovalScreen | — |
| FoundationBackfillCleanupScreen | — |
| FoundationBackfillPlanScreen | — |
| FoundationBackupGrantDirectoryScreen | — |
| FoundationBackupGrantHistoryScreen | — |
| FoundationBackupWriteGrantScreen | — |
| FoundationBundleAuditScreen | — |
| FoundationBundleCycleScreen | — |
| FoundationBundleMigrationScreen | — |
| FoundationBundleRehearsalScreen | — |
| FoundationBundleRetentionScreen | — |
| FoundationCalendarDeliveryMonitorScreen | — |
| FoundationCalendarPushPolicyScreen | — |
| FoundationCertificateEmergencyScreen | — |
| FoundationCertificateKeyRingScreen | — |
| FoundationEnterpriseCycleScreen | — |
| FoundationEnterpriseReportScreen | — |
| FoundationIdentityScreen | — |
| FoundationIncidentInboxScreen | — |
| FoundationIncidentsScreen | — |
| FoundationInstitutionParticipationScreen | — |
| FoundationInstitutionPolicyBackupScreen | — |
| FoundationInstitutionReadinessScreen | — |
| FoundationLearningDeliveryScreen | — |
| FoundationMySecurityScreen | — |
| FoundationOperationsConsole | — |
| FoundationOperationsHealthScreen | — |
| FoundationPolicyHistoryArchiveScreen | — |
| FoundationPolicyRestoreDelegationScreen | — |
| FoundationPolicyRestoreDirectoryScreen | — |
| FoundationPolicyRestoreHistoryScreen | — |
| FoundationRecognitionCatalogScreen | — |
| FoundationRecognitionSecurityScreen | — |
| FoundationRecommendationControlScreen | — |
| FoundationRecommendationHistoryScreen | — |
| FoundationRecoveryBundleScreen | — |
| FoundationRecoveryCycleScreen | — |
| FoundationRecoveryInventoryScreen | — |
| FoundationRecoveryOperationsScreen | — |
| FoundationRecoveryReplicaScreen | — |
| FoundationReportAlertsScreen | — |
| FoundationReportArchiveScreen | — |
| FoundationReportDelegationDirectoryScreen | — |
| FoundationReportDelegationHistoryScreen | — |
| FoundationReportDelegationScreen | — |
| FoundationReportPolicyHistoryScreen | — |
| FoundationReportScheduleScreen | — |
| FoundationReportTrashScreen | — |
| FoundationWalletAuditJobScreen | — |
| FoundationWalletBackfillScreen | — |
| FoundationWalletReconciliationScreen | — |
| HomeAlertsScreen | HorizonEmptyState |
| HomeCoachScreen | HorizonPanel، HorizonSectionHeader، HorizonEmptyState |
| HomeDoctorScreen | — |
| HomeFocusScreen | AcademySelectField، HorizonEmptyState |
| HomeGoalsScreen | HorizonPanel، AcademySelectField |
| HomeJourneyScreen | AcademySelectField، HorizonEmptyState |
| HomeLayoutEditorScreen | HorizonPanel، AcademySelectField، HorizonEmptyState |
| HomeModuleScreen | HorizonPanel، HorizonSectionHeader، AcademySelectField، HorizonEmptyState |
| HomeResumeScreen | AcademySelectField |
| HomeScreen | HorizonPanel، HorizonEmptyState |
| InstitutionLabScreen | — |
| KnowledgeLocalDraftDirectoryScreen | — |
| KnowledgePendingOperationsScreen | — |
| KnowledgePreferencesSyncScreen | — |
| KnowledgePrivateDraftsScreen | — |
| KnowledgeSharedEditorScreen | — |
| KnowledgeStudioScreen | HorizonPanel، AcademySelectField، HorizonEmptyState |
| LabWorkspaceScreen | AcademySelectField |
| LearnerDashboardScreen | HorizonPanel، HorizonSectionHeader، AcademySelectField، HorizonEmptyState |
| LearningGraphScreen | HorizonPanel، HorizonSectionHeader، AcademySelectField، HorizonEmptyState |
| LearningHallAssistantScreen | — |
| LearningHallCommunityScreen | AcademySnowScope/InstitutionVisualTheme، HorizonEmptyState |
| LearningHallControlCenterScreen | — |
| LearningHallInsightsScreen | — |
| LearningHallPdfReaderScreen | AcademySnowScope/InstitutionVisualTheme |
| LearningHallPrivacyScreen | AcademySnowScope/InstitutionVisualTheme |
| LearningHallRetentionScreen | — |
| LearningHallScreen | HorizonPanel، HorizonSectionHeader، AcademySnowScope/InstitutionVisualTheme، HorizonEmptyState |
| LearningHallStudentRightsScreen | AcademySnowScope/InstitutionVisualTheme |
| LearningHallStudyGuideScreen | AcademySnowScope/InstitutionVisualTheme |
| LessonAttachmentsHubScreen | HorizonPanel، HorizonEmptyState |
| LessonAttachmentsScreen | HorizonPanel، AcademySelectField، AcademySnowScope/InstitutionVisualTheme، HorizonEmptyState |
| LessonPresentationScreen | HorizonPanel، AcademySelectField، AcademySnowScope/InstitutionVisualTheme |
| LessonReadingScreen | HorizonPanel، AcademySnowScope/InstitutionVisualTheme |
| LibraryStudioScreen | HorizonPanel، AcademySelectField، HorizonEmptyState |
| LocalFilesScreen | HorizonPanel |
| MediaStudio | HorizonPanel، HorizonSectionHeader، AcademySelectField |
| MediaViewingHistoryScreen | HorizonPanel، AcademySnowScope/InstitutionVisualTheme، HorizonEmptyState |
| NetworkLinkLabScreen | HorizonPanel |
| NetworkTopologyScreen | AcademySelectField |
| NotificationCenter | HorizonPanel |
| ObjectiveQuizScreen | HorizonPanel، AcademySelectField |
| OfficialSystemOrderScreen | — |
| OfflineStudyScreen | HorizonPanel، AcademySnowScope/InstitutionVisualTheme، HorizonEmptyState |
| PerformanceDiagnosticsScreen | HorizonPanel |
| PerformanceIndicatorsScreen | HorizonPanel، HorizonSectionHeader، HorizonEmptyState |
| PreferencesHubScreen | — |
| PrivateMessagesScreen | HorizonEmptyState |
| ProgressDashboardScreen | — |
| ProgressTrackingScreen | HorizonPanel، HorizonSectionHeader، HorizonEmptyState |
| ProjectControlScreen | HorizonPanel، AcademySelectField |
| ProjectTrackerScreen | HorizonPanel، AcademySelectField، HorizonEmptyState |
| PythonTraceScreen | — |
| ScienceLabScreen | HorizonPanel، AcademySelectField |
| SectionContentScreen | HorizonPanel، AcademySelectField |
| SignInScreen | HorizonPanel |
| SpacedReviewScreen | HorizonPanel، HorizonSectionHeader، HorizonEmptyState |
| StudentActivityLogScreen | HorizonSectionHeader، AcademySelectField، HorizonEmptyState |
| StudentCustomizationStudio | AcademySelectField |
| StudyPlannerScreen | HorizonPanel، HorizonSectionHeader، AcademySelectField |
| StudyWorkspace | HorizonPanel، AcademySelectField |
| UnifiedProgressScreen | — |
| _IncidentHistoryScreen | — |
| _KnowledgeAccountScreen | HorizonPanel، AcademySelectField، HorizonEmptyState |
| _ReportsScreen | HorizonEmptyState |
| _ThreadScreen | HorizonEmptyState |
