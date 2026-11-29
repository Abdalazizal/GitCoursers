import '../community/community_hub_screen.dart' show CommunityFocus;
import '../academy/assistant/assistant_hub_screen.dart' show AssistantFocus;

/// Menu entries whose function already exists as a dedicated screen elsewhere
/// in the application.
///
/// Before V6.206 these entries fell through to the generic records template
/// (a titled list with an "add" button), so for example "Settings → Appearance"
/// did not open the real appearance editor. Found by the V6.206 functional
/// sweep that opened all 134 sub-systems in the browser.
///
/// Every built-in menu entry now opens its real function (V6.207). The generic
/// records manager remains for sections and entries the user adds.
enum LinkedScreen {
  /// Appearance and colours editor (`AppearanceScreen`).
  appearance,

  /// Library → storage management tab.
  libraryStorage,

  /// Study workspace, opening its backup export dialog.
  workspaceBackup,

  /// Study workspace, opening its restore (import) dialog.
  workspaceRestore,

  /// Study workspace, opening cloud synchronisation.
  workspaceSync,

  /// Notification centre, notifications tab.
  notifications,

  /// Notification centre, delivery channels tab.
  notificationChannels,

  /// Study planner.
  studyPlanner,

  /// Activity log (home module `section_01_item_06`), which also computes
  /// the consecutive activity days.
  activityLog,

  /// Knowledge and learning-path map (`LearningGraphScreen`).
  knowledgeMap,

  /// My security and privacy centre (cloud account): sessions, privacy
  /// preferences, personal-data requests, consent log, account summary.
  mySecurity,

  /// Ranks, badges and honour board of the signed-in student's institution
  /// (`AcademyRecognitionScreen`, cloud account with an institution).
  recognition,

  /// Training achievements wallet: participation points across courses
  /// (`AcademyParticipationWalletScreen`, cloud account with an institution).
  participationWallet,

  /// Institution exams desk: sitting, marking, official results, appeals
  /// (`AcademyExamDeskScreen`, cloud account).
  institutionExams,

  /// Local objective quiz practice modes (`ObjectiveQuizScreen.practice`).
  quizRandom,
  quizDifficulty,
  quizMistakes,
  quizRetry,

  /// Project board parts (`ProjectTrackerScreen.focus`).
  projectTeams,
  projectSubmissions,
  projectPeerReview,
  projectSupervisorReview,
  projectShowcase,

  /// App lock with the device check (`AppLockScreen`).
  appLockFingerprint,
  appLockFace,

  /// All stored preferences in one place (`PreferencesHubScreen`).
  preferences,

  /// Community entries (`CommunityHubScreen`, one focus each).
  community,

  /// Smart assistant entries (`AssistantHubScreen`, one focus each).
  assistant,

  /// Settings → language, support and about (`AppInfoScreen` tabs).
  appLanguage,
  appSupport,
  appAbout,

  /// Completion statements and electronic verification
  /// (`AcademyCompletionCertificateScreen`, cloud account with an institution).
  certificates,
}

abstract final class HomeSectionLinks {
  /// Library tab index of "إدارة التخزين" (seventh library entry).
  static const libraryStorageTab = 6;

  /// Notification centre tab indices.
  static const notificationsTab = 0, channelsTab = 2;

  static const byChild = <String, LinkedScreen>{
    // الاختبارات
    'section_06_item_03': LinkedScreen.institutionExams, // الاختبارات النهائية
    'section_06_item_04': LinkedScreen.quizRandom, // الأسئلة العشوائية
    'section_06_item_05': LinkedScreen.quizDifficulty, // مستويات الصعوبة
    'section_06_item_07': LinkedScreen.quizMistakes, // تحليل الأخطاء
    'section_06_item_08': LinkedScreen.quizRetry, // إعادة المحاولة
    // التنبيهات: قنوات الإرسال، البريد، واتساب
    'section_09_item_05': LinkedScreen.notificationChannels,
    'section_09_item_06': LinkedScreen.notificationChannels,
    'section_09_item_07': LinkedScreen.notificationChannels,
    // المساعد الذكي: خطة المذاكرة، والبقية إلى مدخل المساعد الحقيقي
    'section_10_item_01': LinkedScreen.assistant, // المحادثات
    'section_10_item_02': LinkedScreen.assistant, // شرح الدروس
    'section_10_item_03': LinkedScreen.assistant, // التلخيص (يصرّح بعدم وجوده)
    'section_10_item_04':
        LinkedScreen.assistant, // توليد الأسئلة (يصرّح بعدم وجوده)
    'section_10_item_05': LinkedScreen.studyPlanner,
    'section_10_item_06': LinkedScreen.assistant, // البحث الدلالي
    'section_10_item_07': LinkedScreen.assistant, // المصادر
    'section_10_item_08': LinkedScreen.assistant, // الخصوصية
    'section_10_item_09': LinkedScreen.assistant, // مراجعة المخرجات
    // الإنجازات (حساب سحابي مرتبط بمؤسسة)
    'section_11_item_01': LinkedScreen.participationWallet, // نقاط الخبرة
    'section_11_item_02': LinkedScreen.recognition, // الشارات
    'section_11_item_03': LinkedScreen.recognition, // المستويات (الرتب)
    'section_11_item_04': LinkedScreen.activityLog, // سلسلة الالتزام
    'section_11_item_05': LinkedScreen.certificates, // الشهادات
    'section_11_item_06': LinkedScreen.recognition, // لوحة الشرف
    'section_11_item_07': LinkedScreen.activityLog, // سجل التعلم
    'section_11_item_08': LinkedScreen.knowledgeMap, // خارطة المهارات
    // المجتمع: نقاش كل درس وجلساته، والمشاركة، والرسائل الخاصة
    'section_12_item_01': LinkedScreen.community, // المنتديات
    'section_12_item_02': LinkedScreen.community, // المجموعات
    'section_12_item_03': LinkedScreen.community, // الرسائل
    'section_12_item_04': LinkedScreen.community, // الأسئلة والأجوبة
    'section_12_item_05': LinkedScreen.community, // الفعاليات
    'section_12_item_06': LinkedScreen.community, // التعاون
    'section_12_item_07': LinkedScreen.community, // الإبلاغ
    'section_12_item_08': LinkedScreen.community, // الإشراف
    // المشاريع
    'section_13_item_03': LinkedScreen.projectTeams, // الفرق
    'section_13_item_04': LinkedScreen.projectSubmissions, // ملفات التسليم
    'section_13_item_05': LinkedScreen.projectPeerReview, // مراجعة الأقران
    'section_13_item_06': LinkedScreen.projectSupervisorReview, // تقييم المشرف
    'section_13_item_08': LinkedScreen.projectShowcase, // معرض الأعمال
    // الملف الشخصي (حساب سحابي)
    'section_14_item_01': LinkedScreen.mySecurity, // بيانات الحساب
    'section_14_item_02': LinkedScreen.mySecurity, // البريد (العنوان والتوثيق)
    'section_14_item_03': LinkedScreen.mySecurity, // الأجهزة (إنهاء الجلسات)
    'section_14_item_04': LinkedScreen.mySecurity, // الأمان
    'section_14_item_07': LinkedScreen.mySecurity, // الخصوصية
    'section_14_item_08': LinkedScreen.participationWallet, // الإنجازات
    'section_14_item_05': LinkedScreen.appLockFingerprint, // البصمة
    'section_14_item_06': LinkedScreen.appLockFace, // الوجه
    'section_14_item_09': LinkedScreen.preferences, // التفضيلات
    // الإعدادات
    'section_15_item_01': LinkedScreen.appearance, // المظهر
    'section_15_item_03': LinkedScreen.appearance, // إمكانية الوصول
    'section_15_item_04': LinkedScreen.libraryStorage, // التخزين
    'section_15_item_05': LinkedScreen.workspaceSync, // المزامنة
    'section_15_item_06': LinkedScreen.workspaceBackup, // النسخ الاحتياطي
    'section_15_item_07': LinkedScreen.workspaceRestore, // الاستعادة
    'section_15_item_08': LinkedScreen.notifications, // الإشعارات
    'section_15_item_02': LinkedScreen.appLanguage, // اللغة
    'section_15_item_09': LinkedScreen.appSupport, // الدعم
    'section_15_item_10': LinkedScreen.appAbout, // حول التطبيق
  };

  static LinkedScreen? forChild(Object? childId) => byChild[childId];

  /// Focus of each community entry.
  static const communityFocus = <String, CommunityFocus>{
    'section_12_item_01': CommunityFocus.forums,
    'section_12_item_02': CommunityFocus.groups,
    'section_12_item_03': CommunityFocus.messages,
    'section_12_item_04': CommunityFocus.questions,
    'section_12_item_05': CommunityFocus.events,
    'section_12_item_06': CommunityFocus.collaboration,
    'section_12_item_07': CommunityFocus.reporting,
    'section_12_item_08': CommunityFocus.moderation,
  };

  /// Focus of each assistant entry.
  static const assistantFocus = <String, AssistantFocus>{
    'section_10_item_01': AssistantFocus.conversations,
    'section_10_item_02': AssistantFocus.explain,
    'section_10_item_03': AssistantFocus.summarize,
    'section_10_item_04': AssistantFocus.questions,
    'section_10_item_06': AssistantFocus.search,
    'section_10_item_07': AssistantFocus.sources,
    'section_10_item_08': AssistantFocus.privacy,
    'section_10_item_09': AssistantFocus.review,
  };

  /// Tab to open in the notification centre for a notifications-section entry.
  static int notificationTabFor(Object? childId) =>
      forChild(childId) == LinkedScreen.notificationChannels
          ? channelsTab
          : notificationsTab;
}
