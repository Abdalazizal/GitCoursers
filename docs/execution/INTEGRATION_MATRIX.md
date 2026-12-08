# مصفوفة التكامل
> مولَّد آليًا من المصدر بواسطة `tool/audit/generate_matrices.py` عند الإيداع `9e8ad31`. أعد تشغيله بعد أي تعديل.

## 1. التكامل بين الواجهة والخادم (دوال Firebase)

العدّ مأخوذ من الوحدة الفعلية `backend/functions/index.cjs` بعد تحميلها، وليس من البحث النصي.

| المؤشر | العدد |
|---|---:|
| دوال `onCall` يصدّرها الخادم | 345 |
| منها يستدعيها التطبيق (اسمها مذكور في `lib/`) | 336 |
| منها لا يذكرها التطبيق | 9 |
| أسماء يستدعيها التطبيق ولا يصدّرها الخادم | 0 |
| مهام مجدولة `onSchedule` | 25 |
| نقاط HTTP `onRequest` | 1 |
| مشغلات Firestore/Storage | 4 |

كل اسم يستدعيه التطبيق موجود في الخادم.

### دوال الخادم التي لا يستدعيها التطبيق

| الدالة | الحالة بعد قراءة تعريفها |
|---|---|
| academyAssistantPolicy | بديلها academyAssistantQuotaStatus الذي يعيد السياسة مع الحصة لشاشة المساعد |
| foundationReadIncidentNotification | المفردة؛ التطبيق يستخدم foundationReadIncidentNotifications للدفعات |
| foundationRevokePermanentBadge | مغلقة عمدًا: ترفض دائمًا وتحيل إلى مسار الاعتماد المستقل للسحب |
| foundationUpdateMyPrivacy | بديلها foundationReviseMyConsent (مراجعات موافقة مؤرخة منذ V6.98) في «أماني وخصوصيتي» |
| knowledgeComparePrivateSnapshot | بديلها: الاستوديو يقرأ النسخة السحابية ويحسب المقارنة محليًا قبل الاختيار |
| knowledgeListShareComments | قديمة؛ التطبيق يستخدم knowledgePageShareComments |
| knowledgeListShares | قديمة؛ التطبيق يستخدم الإصدار المقسّم إلى صفحات knowledgePageShares |
| knowledgeMergePrivateSnapshot | بديلها knowledgeUnionPrivateSnapshot (الدمج نفسه دون حذف) في الاستوديو |
| knowledgeRestoreShareRevision | بديلها معاينة/تنفيذ الاستعادة knowledgePreviewShareRestore/CommitShareRestore |

### المهام المجدولة والمشغلات

| الدالة | النوع |
|---|---|
| academyCalendarBackgroundReconcile | onSchedule |
| academyCalendarDeliverReminders | onSchedule |
| academyCalendarMaterializeReminders | onSchedule |
| academyCalendarOAuthCallback | onRequest |
| academyCleanupExpiredCertificateGrants | onSchedule |
| academyCleanupExpiredRecognitionBoard | onSchedule |
| academyCompetencyCohortBackgroundTick | onSchedule |
| academyCompetencyEvidenceCleanup | onSchedule |
| academyCompetencyEvidenceReconcile | onSchedule |
| academyCompetencyGapBackgroundTick | onSchedule |
| academyCompetencyMalwareScan | google.cloud.storage.object.v1.finalized |
| academyCurriculumImportJobTick | onSchedule |
| academyCurriculumStorageRecovery | onSchedule |
| academyExpireBadgeRevocations | onSchedule |
| academyLearningDeliveryCleanup | onSchedule |
| academyLearningEmailWorker | onSchedule |
| academyLearningPushWorker | onSchedule |
| academyPrerequisiteBackgroundTick | onSchedule |
| academyPrerequisiteUnlockTick | onSchedule |
| academyRecommendationArchiveCleanup | onSchedule |
| academyRecommendationCleanup | onSchedule |
| academyRecommendationWorker | onSchedule |
| academyTrainingDeadlineTick | onSchedule |
| academyWalletAuditWorker | onSchedule |
| foundationAutoEscalation | onSchedule |
| foundationReportScheduleWorker | onSchedule |
| metricsHealth | onSchedule |
| rebuildOnAssessment | google.cloud.firestore.document.v1.written |
| rebuildOnEnrollment | google.cloud.firestore.document.v1.written |
| rebuildOnTask | google.cloud.firestore.document.v1.written |

### الدوال التي يستدعيها التطبيق

| الدالة | عدد الملفات/المواضع التي تذكرها |
|---|---|
| academyAcademicCorrectionDecision | 1 |
| academyAcademicCorrectionGet | 1 |
| academyAcademicCorrectionHistory | 1 |
| academyAcademicCorrectionPropose | 1 |
| academyAcademicCorrectionQueue | 1 |
| academyAcademicCorrectionSourceStatus | 1 |
| academyAssetFinalize | 2 |
| academyAssetPrepare | 1 |
| academyAssetReview | 1 |
| academyAssistantQuotaStatus | 2 |
| academyCalendarConnect | 3 |
| academyCalendarPush | 8 |
| academyCalendarReconcile | 4 |
| academyClaimPermanentBadges | 1 |
| academyCompetencies | 6 |
| academyCourseProgress | 1 |
| academyCreateCertificateGrant | 1 |
| academyCreateSignedCertificateGrant | 1 |
| academyCrossCourseRecommendations | 1 |
| academyCurriculumImport | 1 |
| academyCurriculumOcr | 1 |
| academyCurriculumOcrBatch | 1 |
| academyCurriculumStorage | 1 |
| academyCurriculumWorkspace | 1 |
| academyDailySchedule | 1 |
| academyDelegatedEnterpriseReport | 1 |
| academyDelegatedOperationsHealth | 1 |
| academyDelegatedPolicyBackup | 1 |
| academyDelegatedReportArchive | 2 |
| academyDepartmentAccess | 2 |
| academyDepartmentAttendanceAudit | 1 |
| academyDepartmentAttendanceCoverage | 1 |
| academyDepartmentAttendanceDecision | 1 |
| academyDepartmentAttendanceInsights | 1 |
| academyDepartmentAttendanceList | 1 |
| academyDepartmentAttendanceMySheets | 1 |
| academyDepartmentAttendancePrepare | 1 |
| academyDepartmentAttendanceSave | 1 |
| academyDepartmentAttendanceSummary | 1 |
| academyDepartmentAudit | 1 |
| academyDepartmentBackupStatus | 1 |
| academyDepartmentBatchSave | 1 |
| academyDepartmentCalendar | 1 |
| academyDepartmentDecision | 1 |
| academyDepartmentExternalIdentityAudit | 1 |
| academyDepartmentExternalIdentityDecision | 1 |
| academyDepartmentExternalIdentityList | 3 |
| academyDepartmentExternalIdentityPropose | 1 |
| academyDepartmentExternalImport | 1 |
| academyDepartmentExternalSourceAudit | 1 |
| academyDepartmentExternalSourceDecision | 1 |
| academyDepartmentExternalSourceList | 3 |
| academyDepartmentExternalSourcePropose | 1 |
| academyDepartmentExternalStatus | 1 |
| academyDepartmentExternalSyncStatus | 1 |
| academyDepartmentGrant | 1 |
| academyDepartmentGrantDecision | 1 |
| academyDepartmentGrantList | 3 |
| academyDepartmentList | 1 |
| academyDepartmentReconciliation | 1 |
| academyDepartmentRoster | 1 |
| academyDepartmentSave | 1 |
| academyDiscoverLearningDirectory | 1 |
| academyExamDesk | 1 |
| academyExamDirectory | 1 |
| academyExamQuestionBank | 1 |
| academyExaminationDecision | 1 |
| academyExaminationSave | 1 |
| academyExaminationStudio | 1 |
| academyExecutePolicyRestoreDelegation | 1 |
| academyGetCertificateSharePolicy | 1 |
| academyIssueCompletionCertificate | 2 |
| academyLearningActivity | 1 |
| academyLearningCompletion | 6 |
| academyLearningDeliveryDevices | 1 |
| academyLearningDeliveryPreferences | 1 |
| academyLearningHallAssistant | 1 |
| academyLearningHallCohortAnalytics | 1 |
| academyLearningHallDiscussion | 6 |
| academyLearningHallInsights | 1 |
| academyLearningHallJournal | 1 |
| academyLearningHallOfflineEntitlement | 1 |
| academyLearningHallPlayback | 2 |
| academyLearningHallPolicy | 2 |
| academyLearningHallRetention | 1 |
| academyLearningHallSessions | 3 |
| academyLearningHallSourceSearch | 1 |
| academyLearningInbox | 1 |
| academyLessonStudio | 2 |
| academyListCertificateGrants | 1 |
| academyListCompletionCertificates | 1 |
| academyListPermanentBadges | 1 |
| academyOfficialDecision | 1 |
| academyOfficialGet | 1 |
| academyOfficialHistory | 1 |
| academyOfficialQueue | 1 |
| academyOfficialSaveDraft | 1 |
| academyOwnBackupWriteGrant | 1 |
| academyOwnPolicyRestoreDelegation | 1 |
| academyOwnPolicyRestoreHistory | 1 |
| academyParticipationBackfill | 1 |
| academyParticipationWallet | 1 |
| academyParticipationWalletAudit | 1 |
| academyPracticeQuiz | 1 |
| academyPrerequisites | 2 |
| academyPrivateMessages | 1 |
| academyProgramAdmissions | 10 |
| academyRecognitionBoard | 1 |
| academyRecognitionPublish | 1 |
| academyRecognitionView | 1 |
| academyRecommendationArchive | 1 |
| academyRecommendationAutomation | 1 |
| academyRecommendationWalk | 1 |
| academyReview | 1 |
| academyRevokeAllCertificateGrants | 1 |
| academyRevokeCertificateGrant | 1 |
| academySaveDraft | 1 |
| academySavedRecommendations | 1 |
| academyStudentUnitAssets | 3 |
| academyTraining | 1 |
| academyTrainingReminder | 1 |
| academyUnitAvailability | 5 |
| academyUnitBatchProof | 1 |
| academyUnitDecide | 1 |
| academyUnitLessonMove | 1 |
| academyUnitPropose | 1 |
| academyVerifiedAnalytics | 1 |
| academyVerifyCertificateGrant | 1 |
| academyVerifyCompletionCertificate | 2 |
| academyVerifySignedCertificateGrant | 1 |
| academyWalletSelfAudit | 1 |
| academyWalletVerificationStatus | 1 |
| academyWeekControl | 1 |
| foundationApproveAdminRole | 1 |
| foundationAssistantPolicy | 1 |
| foundationAssistantPolicyHistory | 1 |
| foundationAssistantRetention | 1 |
| foundationAssistantUsage | 1 |
| foundationAuditPage | 1 |
| foundationBackfillPlanCleanup | 2 |
| foundationBackupWriteGrant | 2 |
| foundationBackupWriteGrantDirectory | 1 |
| foundationBackupWriteGrantHistory | 1 |
| foundationBadgeRevocationHistory | 1 |
| foundationCalendarDeliveryMonitor | 1 |
| foundationCalendarPushPolicy | 2 |
| foundationCertificateEmergency | 2 |
| foundationCertificateHistory | 1 |
| foundationCertificateKeyRing | 1 |
| foundationCertificateRegistry | 1 |
| foundationCertificateSharePolicyHistory | 1 |
| foundationCleanupCertificateGrants | 1 |
| foundationCleanupRecognitionBoard | 1 |
| foundationCleanupRecommendationArchive | 1 |
| foundationCleanupRecommendations | 1 |
| foundationConfigureIntegration | 1 |
| foundationCreateIncident | 1 |
| foundationCreateInstitutionPolicyBundle | 1 |
| foundationCreateRecognitionBackup | 1 |
| foundationCreateSettingsBackup | 1 |
| foundationDashboardSummary | 1 |
| foundationDecideBadgeRevocation | 1 |
| foundationEnterpriseReport | 1 |
| foundationEnterpriseReportArchive | 1 |
| foundationExpireBadgeRevocations | 1 |
| foundationExportMyAccountSummary | 1 |
| foundationFindUser | 1 |
| foundationGetCertificateSharePolicy | 1 |
| foundationGetIncident | 1 |
| foundationGetIncidentGovernance | 1 |
| foundationGetInstitutionParticipationPolicy | 1 |
| foundationGetMySecurity | 1 |
| foundationGetRecognitionCatalog | 1 |
| foundationGetRelease | 1 |
| foundationGetSettings | 1 |
| foundationIdentityStatus | 1 |
| foundationIncidentHistory | 1 |
| foundationIncidentNotifications | 1 |
| foundationIncidentSummary | 1 |
| foundationInspectCertificateGrantControl | 1 |
| foundationInspectCompletionCertificate | 1 |
| foundationInspectOperation | 1 |
| foundationInstitutionParticipationHistory | 1 |
| foundationInstitutionReadiness | 1 |
| foundationLearningDeliveryPolicy | 2 |
| foundationLearningDeliveryReport | 1 |
| foundationListAdminApprovals | 1 |
| foundationListBadgeRevocations | 1 |
| foundationListIncidents | 1 |
| foundationListInstitutionPolicyBundles | 1 |
| foundationListIntegrations | 1 |
| foundationListMyPrivacyRequests | 1 |
| foundationListPermanentBadges | 1 |
| foundationListPrivacyRequestsAdmin | 2 |
| foundationListRecognitionBackups | 1 |
| foundationListSettingsBackups | 1 |
| foundationListUsers | 2 |
| foundationMonitorSummary | 1 |
| foundationMyAccountAudit | 1 |
| foundationMySecurityEvents | 1 |
| foundationOperationsHealth | 1 |
| foundationOperationsPage | 2 |
| foundationPolicyRestoreDelegation | 3 |
| foundationPolicyRestoreDirectory | 1 |
| foundationPolicyRestoreHistory | 1 |
| foundationPreviewInstitutionPolicyBundle | 1 |
| foundationPreviewRecognitionBackup | 1 |
| foundationPreviewSettingsRestore | 1 |
| foundationPreviewWalletReconciliation | 1 |
| foundationPublishRelease | 1 |
| foundationReadIncidentNotifications | 1 |
| foundationReadNextIncidentNotifications | 1 |
| foundationReassignDecisionStages | 1 |
| foundationRecognitionBoardEmergency | 1 |
| foundationRecognitionCatalogHistory | 1 |
| foundationRecommendationArchiveStatus | 1 |
| foundationRecommendationPolicy | 4 |
| foundationRecommendationPolicyHistory | 1 |
| foundationRecommendationStatus | 1 |
| foundationRegisterDevice | 1 |
| foundationRegisterPortablePolicyBundle | 1 |
| foundationRemoveDevice | 1 |
| foundationRepairWalletAggregate | 1 |
| foundationReportAlerts | 1 |
| foundationReportDelegation | 2 |
| foundationReportDelegationDirectory | 1 |
| foundationReportDelegationHistory | 1 |
| foundationReportRetention | 2 |
| foundationReportSchedule | 6 |
| foundationReportTrash | 1 |
| foundationRequestAdminApproval | 1 |
| foundationRequestBadgeRevocation | 1 |
| foundationRestoreAssistantPolicy | 1 |
| foundationRestoreInstitutionPolicyBundle | 1 |
| foundationRestoreRecognitionBackup | 1 |
| foundationRestoreSettingsBackup | 1 |
| foundationReviewIncident | 1 |
| foundationReviewPrivacyRequest | 1 |
| foundationReviseMyConsent | 1 |
| foundationRevokeCompletionCertificate | 1 |
| foundationRevokeMySessions | 1 |
| foundationRevokeStudentCertificateGrants | 1 |
| foundationRevokeUserSessions | 1 |
| foundationRiskAnalytics | 1 |
| foundationSaveAssistantPolicy | 1 |
| foundationSaveCertificateSharePolicy | 1 |
| foundationSaveIncidentGovernance | 1 |
| foundationSaveInstitutionParticipationPolicy | 1 |
| foundationSaveParticipationPolicy | 1 |
| foundationSaveRecognitionCatalog | 1 |
| foundationSetAccountDisabled | 1 |
| foundationSetRole | 1 |
| foundationSetSetting | 1 |
| foundationSubmitPrivacyRequest | 1 |
| foundationTransitionIncident | 1 |
| foundationUpdateIncidentPlan | 1 |
| foundationWalletAuditBatchStart | 1 |
| foundationWalletAuditJob | 1 |
| foundationWalletAuditJobs | 1 |
| foundationWalletAuditWorkerStatus | 1 |
| foundationWalletAutomationPolicy | 2 |
| foundationWalletBackfillDirectory | 2 |
| foundationWalletBackfillHistory | 1 |
| foundationWalletBackfillPlan | 3 |
| foundationWalletBatchBackfill | 2 |
| foundationWalletDirectory | 1 |
| foundationWalletSelfAuditPolicy | 2 |
| institutionCommitVisualHistoryPrune | 1 |
| institutionListVisualHistory | 1 |
| institutionPreviewVisualHistoryPrune | 1 |
| institutionReadVisualProfile | 1 |
| institutionRestoreVisualHistory | 1 |
| institutionWriteVisualProfile | 1 |
| knowledgeAddShareComment | 1 |
| knowledgeChangeShareRole | 1 |
| knowledgeCommitPrivateResolution | 2 |
| knowledgeCommitSharePreview | 1 |
| knowledgeCommitShareResolution | 1 |
| knowledgeCommitShareRestore | 1 |
| knowledgeCreateShare | 1 |
| knowledgeDeletePrivateShareDraft | 1 |
| knowledgeDeleteShareComment | 1 |
| knowledgeEditShare | 1 |
| knowledgeEditShareWithReceipt | 1 |
| knowledgeListPreferencesHistory | 1 |
| knowledgeListPrivateHistory | 1 |
| knowledgeLookupShareEditReceipt | 1 |
| knowledgeMergePreferences | 3 |
| knowledgePagePrivateShareDrafts | 1 |
| knowledgePageShareComments | 1 |
| knowledgePageShareEditReceipts | 1 |
| knowledgePageShares | 1 |
| knowledgePlanShareResolution | 1 |
| knowledgePollShare | 1 |
| knowledgePreviewPreferencesMerge | 1 |
| knowledgePreviewPreferencesResolution | 1 |
| knowledgePreviewPrivateResolution | 2 |
| knowledgePreviewShareEdit | 1 |
| knowledgePreviewShareRestore | 1 |
| knowledgePulseShareDevice | 1 |
| knowledgePulseSharePresence | 1 |
| knowledgeReadPreferences | 4 |
| knowledgeReadPrivateHistory | 1 |
| knowledgeReadPrivateShareDraft | 1 |
| knowledgeReadPrivateSnapshot | 2 |
| knowledgeReadShare | 2 |
| knowledgeReadShareEditReceipt | 1 |
| knowledgeResolvePreferences | 1 |
| knowledgeRestorePreferencesHistory | 1 |
| knowledgeRevokeShare | 1 |
| knowledgeSavePrivateShareDraft | 1 |
| knowledgeShareHistory | 1 |
| knowledgeUnionPrivateSnapshot | 1 |
| knowledgeWritePreferences | 1 |
| knowledgeWritePrivateSnapshot | 1 |
| labAbandon | 1 |
| labAnalytics | 1 |
| labAssign | 1 |
| labClone | 1 |
| labConfigureGrading | 1 |
| labCreate | 1 |
| labDeleteTemplate | 1 |
| labEditTemplate | 1 |
| labGetTemplate | 1 |
| labList | 1 |
| labListTemplates | 1 |
| labPublish | 1 |
| labRenameTemplate | 1 |
| labReview | 1 |
| labRosterReport | 1 |
| labSaveTemplate | 1 |
| labStart | 1 |
| labSubmissions | 1 |
| labSubmit | 1 |
| labUpdate | 1 |
| labUseTemplate | 1 |

## 2. التكامل الداخلي بين الأنظمة (استيرادات بين النطاقات)

كل صف يعني أن ملفات النطاق الأول تستورد من الثاني، أي اعتماد فعلي في الكود. يظهر أعلى 80 ربطًا.

| من | إلى | عدد الاستيرادات |
|---|---|---|
| features/academy | core/academy | 172 |
| features/home | core/home | 127 |
| features/knowledge | core/knowledge | 119 |
| features/home | core/learning | 96 |
| features/academy | core/security | 86 |
| features/academy | core/errors | 60 |
| core/home | core/learning | 57 |
| features/administration | core/academy | 49 |
| features/administration | core/administration | 43 |
| features/workspace | core/learning | 43 |
| features/home | core/catalog | 26 |
| features/academy | core/storage | 21 |
| features/administration | core/security | 21 |
| features/home | core/storage | 20 |
| features/home | core/errors | 19 |
| features/home | features/workspace | 19 |
| features/workspace | core/home | 19 |
| features/workspace | core/storage | 16 |
| core/learning | core/export | 14 |
| features/workspace | core/content | 14 |
| core/academy | core/security | 13 |
| features/labs | core/labs | 13 |
| features/learning | core/learning | 12 |
| core/knowledge | core/catalog | 11 |
| features/enterprise | core/enterprise | 10 |
| features/home | features/academy | 10 |
| features/workspace | core/errors | 9 |
| features/academy | core/learning | 8 |
| core/storage | core/academy | 7 |
| features/academy | core/assessments | 7 |
| features/workspace | core/academy | 7 |
| core/administration | core/export | 6 |
| core/knowledge | core/storage | 6 |
| features/administration | features/academy | 6 |
| features/calendar | core/calendar | 6 |
| features/enterprise | core/catalog | 6 |
| features/home | core/calendar | 6 |
| features/home | core/notifications | 6 |
| features/knowledge | features/administration | 6 |
| features/workspace | core/catalog | 6 |
| features/workspace | core/notifications | 6 |
| core/academy | core/export | 5 |
| core/knowledge | core/security | 5 |
| core/knowledge | core/serialization | 5 |
| core/storage | core/learning | 5 |
| features/academy | features/library | 5 |
| features/labs | core/storage | 5 |
| features/workspace | core/cloud | 5 |
| core/academy | core/storage | 4 |
| core/home | core/storage | 4 |
| core/notifications | core/learning | 4 |
| features/academy | core/export | 4 |
| features/assessments | core/academy | 4 |
| features/assessments | core/errors | 4 |
| features/auth | features/administration | 4 |
| features/home | core/cloud | 4 |
| features/home | features/assessments | 4 |
| features/home | features/calendar | 4 |
| features/home | features/learning | 4 |
| features/home | features/library | 4 |
| core/academy | core/learning | 3 |
| core/catalog | core/storage | 3 |
| core/home | core/academy | 3 |
| core/home | core/calendar | 3 |
| core/home | core/export | 3 |
| core/learning | core/home | 3 |
| core/storage | core/knowledge | 3 |
| features/academy | features/assessments | 3 |
| features/delivery | core/delivery | 3 |
| features/enterprise | core/errors | 3 |
| features/enterprise | core/storage | 3 |
| features/home | core/assessments | 3 |
| features/home | features/knowledge | 3 |
| features/home | features/labs | 3 |
| features/knowledge | core/storage | 3 |
| features/labs | core/errors | 3 |
| features/projects | core/projects | 3 |
| features/workspace | core/knowledge | 3 |
| core/administration | core/serialization | 2 |
| core/enterprise | core/storage | 2 |

## 3. ربط القائمة بالوظائف الموجودة

| عنصر القائمة | الشاشة المرتبطة |
|---|---|
| section_06_item_03 | institutionExams |
| section_06_item_04 | quizRandom |
| section_06_item_05 | quizDifficulty |
| section_06_item_07 | quizMistakes |
| section_06_item_08 | quizRetry |
| section_09_item_05 | notificationChannels |
| section_09_item_06 | notificationChannels |
| section_09_item_07 | notificationChannels |
| section_10_item_01 | assistant |
| section_10_item_02 | assistant |
| section_10_item_03 | assistant |
| section_10_item_04 | assistant |
| section_10_item_05 | studyPlanner |
| section_10_item_06 | assistant |
| section_10_item_07 | assistant |
| section_10_item_08 | assistant |
| section_10_item_09 | assistant |
| section_11_item_01 | participationWallet |
| section_11_item_02 | recognition |
| section_11_item_03 | recognition |
| section_11_item_04 | activityLog |
| section_11_item_05 | certificates |
| section_11_item_06 | recognition |
| section_11_item_07 | activityLog |
| section_11_item_08 | knowledgeMap |
| section_12_item_01 | community |
| section_12_item_02 | community |
| section_12_item_03 | community |
| section_12_item_04 | community |
| section_12_item_05 | community |
| section_12_item_06 | community |
| section_12_item_07 | community |
| section_12_item_08 | community |
| section_13_item_03 | projectTeams |
| section_13_item_04 | projectSubmissions |
| section_13_item_05 | projectPeerReview |
| section_13_item_06 | projectSupervisorReview |
| section_13_item_08 | projectShowcase |
| section_14_item_01 | mySecurity |
| section_14_item_02 | mySecurity |
| section_14_item_03 | mySecurity |
| section_14_item_04 | mySecurity |
| section_14_item_05 | appLockFingerprint |
| section_14_item_06 | appLockFace |
| section_14_item_07 | mySecurity |
| section_14_item_08 | participationWallet |
| section_14_item_09 | preferences |
| section_15_item_01 | appearance |
| section_15_item_02 | appLanguage |
| section_15_item_03 | appearance |
| section_15_item_04 | libraryStorage |
| section_15_item_05 | workspaceSync |
| section_15_item_06 | workspaceBackup |
| section_15_item_07 | workspaceRestore |
| section_15_item_08 | notifications |
| section_15_item_09 | appSupport |
| section_15_item_10 | appAbout |
