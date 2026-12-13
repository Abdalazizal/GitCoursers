import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../core/home/home_metrics_trends.dart';
import '../../core/home/premium_dashboard_metrics.dart';
import '../../app/widgets/premium_analytics.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../core/home/home_launch_shortcut.dart';
import 'package:flutter/services.dart';
import '../../core/home/home_source_health.dart';
import '../home/global_command_palette.dart';
import '../../app/brand/academy_brand.dart';
import 'widgets/academy_hero.dart';
import 'widgets/section_system_map.dart';
import 'widgets/home_today_timeline.dart';
import 'widgets/section_view_designer.dart';
import '../academy/learning_hall_screen.dart';
import '../academy/offline_study_screen.dart';
import '../academy/media_viewing_history_screen.dart';
import '../academy/lesson_presentation_screen.dart';
import '../academy/lesson_attachments_hub_screen.dart';
import '../workspace/media_studio.dart';
import '../library/local_files_screen.dart';
import '../notifications/notification_center.dart';
import '../delivery/project_control_screen.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../core/catalog/catalog_help.dart';
import '../../core/catalog/catalog_search.dart';
import '../../core/catalog/section_style.dart';
import '../../core/catalog/section_view_preferences.dart';
import 'catalog_navigation.dart';
import '../enterprise/enterprise_workbench_screen.dart';
import '../enterprise/enterprise_portfolio_screen.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/dashboard_focus.dart';
import '../../core/learning/assessment_engine.dart';
import 'home_module_screen.dart';
import 'home_section_links.dart';
import '../administration/foundation_my_security_screen.dart';
import '../academy/academy_recognition_screen.dart';
import '../academy/academy_participation_wallet_screen.dart';
import '../academy/academy_completion_certificate_screen.dart';
import 'navigation/home_route_keys.dart';
import 'navigation/home_navigation_policy.dart';
import 'navigation/home_catalog_cache.dart';
import 'home_coach_screen.dart';
import 'home_focus_screen.dart';
import 'home_layout_editor_screen.dart';
import 'home_goals_screen.dart';
import 'home_resume_screen.dart';
import 'home_journey_screen.dart';
import 'home_doctor_screen.dart';
import '../../core/home/home_hub.dart';
import '../../core/home/home_deep_link.dart';
import 'section_content_screen.dart';
import '../assessments/objective_quiz_screen.dart';
import '../assessments/academy_exam_desk_screen.dart';
import '../settings/app_info_screen.dart';
import '../academy/assistant/assistant_hub_screen.dart';
import '../community/community_hub_screen.dart';
import '../community/private_messages_screen.dart';
import '../security/app_lock_screen.dart';
import '../settings/preferences_hub_screen.dart';
import '../../core/assessments/quiz_practice.dart';
import '../academy/curriculum_studio_screen.dart';
import '../labs/lab_workspace_screen.dart';
import '../labs/science_lab_screen.dart';
import '../workspace/spaced_review_screen.dart';
import '../labs/network_link_lab_screen.dart';
import '../knowledge/knowledge_studio_screen.dart';
import '../calendar/academic_calendar_screen.dart';
import '../library/library_studio_screen.dart';
import '../projects/project_tracker_screen.dart';
import '../../core/security/access_policy.dart';
import 'catalog_manager_screen.dart';
import 'catalog_insights_screen.dart';
import 'learner_dashboard_screen.dart';
import '../workspace/assessment_insights_screen.dart';
import '../learning/learning_graph_screen.dart';
import '../workspace/study_workspace.dart';
import '../workspace/study_planner_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import '../../app/design_tokens.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/horizon_motion_surface.dart';
import '../../core/storage/local_store.dart';
import '../../core/catalog/section_repository.dart';
import '../../app/appearance.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/performance_profile.dart';
import 'dart:async';
import '../../app/widgets/performance_diagnostics_screen.dart';
import '../../app/widgets/horizon_motion_list.dart';

import '../../core/errors/academy_error_text.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen(
      {super.key,
      required this.store,
      required this.appearance,
      required this.onToggleTheme,
      this.canManageSections = false,
      this.offlineMode = false,
      this.accountActions = const []});
  final LocalStore store;
  final Appearance appearance;
  final VoidCallback onToggleTheme;
  final bool canManageSections;
  final bool offlineMode;
  final List<Widget> accountActions;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _shortcutChannel = MethodChannel('smart_horizons/shortcuts_v1');

  @override
  void initState() {
    super.initState();
    try {
      _compactNavigation = widget.store.read('visual_nav_compact_v391') == '1';
      _focusSections = widget.store.read('section_focus_v6204') != '0';
    } catch (_) {
      _compactNavigation = false;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      _shortcutChannel.setMethodCallHandler(_onLauncherCall);
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _takeLauncherShortcut());
    }
  }

  @override
  void dispose() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      _shortcutChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  Future<dynamic> _onLauncherCall(MethodCall call) async {
    if (call.method == 'opened') {
      _openLauncherShortcut(HomeLaunchShortcut.validId(call.arguments));
    }
    return null;
  }

  Future<void> _takeLauncherShortcut() async {
    try {
      final id = HomeLaunchShortcut.validId(
          await _shortcutChannel.invokeMethod<Object?>('takePending'));
      _openLauncherShortcut(id);
    } catch (_) {/* no launcher link; the app opens normally */}
  }

  /// Opens the shortcuts module and runs the requested action from it.
  void _openLauncherShortcut(String? id) {
    if (id == null || !mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HomeModuleScreen(
            store: widget.store,
            appearance: widget.appearance,
            moduleId: 'section_01_item_08',
            title: 'اختصارات مخصصة',
            launchShortcut: id,
            onSearch: () => _showGlobalSearch(_lastSections))));
  }

  late final SectionRepository repository = SectionRepository(widget.store);
  late Future<List<Map<String, dynamic>>> sectionsFuture = repository.load();
  String? selectedId =
      kIsWeb ? HomeDeepLink.section(Uri.base.queryParameters) : null;
  bool _startupLinkConsumed = false;
  final GlobalKey<ScaffoldState> _shellKey = GlobalKey<ScaffoldState>();
  bool _localCatalogEditing = false;
  // UI preference only: no curriculum, account or section data is touched.
  bool _compactNavigation = false;
  bool _focusSections = true;
  bool _focusSaving = false;
  Future<void> _toggleSectionFocus() async {
    if (_focusSaving) return;
    final previous = _focusSections;
    setState(() {
      _focusSaving = true;
      _focusSections = !previous;
    });
    try {
      await widget.store
          .write('section_focus_v6204', _focusSections ? '1' : '0');
    } catch (_) {
      if (mounted) {
        setState(() => _focusSections = previous);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر حفظ وضع التركيز')));
      }
    } finally {
      if (mounted) setState(() => _focusSaving = false);
    }
  }

  bool _navPreferenceBusy = false;
  bool _openingChild = false;
  bool _drawerNavigationPending = false;
  bool _refreshingSections = false;
  int _catalogRevision = 0;
  final List<String> _sectionHistory = [];

  void _activateSection(String id) {
    if (!mounted || id == selectedId) return;
    final old = selectedId ?? HomeHub.sectionId;
    if (_sectionHistory.isEmpty || _sectionHistory.last != old) {
      _sectionHistory.add(old);
      if (_sectionHistory.length > 20) _sectionHistory.removeAt(0);
    }
    setState(() => selectedId = id);
  }

  void _backToPreviousSection() {
    if (!mounted) return;
    if (_sectionHistory.isNotEmpty) {
      setState(() => selectedId = _sectionHistory.removeLast());
    } else if (selectedId != HomeHub.sectionId) {
      setState(() => selectedId = HomeHub.sectionId);
    }
  }

  /// Wait until the drawer has begun closing before pushing a page. This
  /// prevents the drawer route from covering a newly opened child route.
  void _openChildFromDrawer(
      Map<String, dynamic> section, Map<String, dynamic> child) {
    if (_drawerNavigationPending || _openingChild || !mounted) return;
    _drawerNavigationPending = true;
    _shellKey.currentState?.closeDrawer();
    Future<void>.delayed(HomeNavigationPolicy.drawerCloseDelay, () {
      _drawerNavigationPending = false;
      if (mounted) _openChild(section, child);
    });
  }

  void _selectFromDrawer(String id) {
    if (!mounted) return;
    _shellKey.currentState?.closeDrawer();
    _activateSection(id);
  }

  Future<void> _toggleNavigationDensity() async {
    if (_navPreferenceBusy) return;
    final previous = _compactNavigation;
    setState(() {
      _navPreferenceBusy = true;
      _compactNavigation = !previous;
    });
    try {
      await widget.store
          .write('visual_nav_compact_v391', _compactNavigation ? '1' : '0');
    } catch (_) {
      if (!mounted) return;
      setState(() => _compactNavigation = previous);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('تعذر حفظ عرض القائمة الجانبية، لم تتغير بيانات الأقسام.')));
    } finally {
      if (mounted) setState(() => _navPreferenceBusy = false);
    }
  }

  bool get _mayEditCatalog => AccessPolicy.canEditCatalog(
      connectedAdmin: widget.canManageSections,
      offlineMode: widget.offlineMode,
      localOwnerConfirmed: _localCatalogEditing);

  Future<void> _toggleLocalCatalogEditing() async {
    if (!widget.offlineMode) return;
    if (_localCatalogEditing) {
      setState(() => _localCatalogEditing = false);
      return;
    }
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إدارة الفهرس المحلي على هذا الجهاز'),
                content: const Text(
                    'هذا الوضع مخصص لتعديل أقسام نسختك المحلية فقط. لا يُنشئ حساب مدير ولا يمنح صلاحيات سحابية. على الأجهزة المشتركة يمكن لأي شخص لديه وصول للتطبيق تغيير هذه البيانات. خذ نسخة احتياطية قبل تعديل بنية الأقسام.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تفعيل الإدارة المحلية'))
                ]));
    if (confirmed == true && mounted) {
      setState(() => _localCatalogEditing = true);
    }
  }

  /// Refresh reads the actual catalogue and reports success only after it
  /// has loaded. Keep the previous screen available if the local store fails.
  Future<bool> reload() async {
    if (!mounted || _refreshingSections) return false;
    setState(() => _refreshingSections = true);
    try {
      final refreshed = await repository.load();
      if (!mounted) return false;
      setState(() {
        sectionsFuture = Future.value(refreshed);
        // Recreate the current section details so its search, sorting,
        // view preferences and child cache really refresh as well.
        _catalogRevision += 1;
        final visibleIds = refreshed
            .where((e) => e['enabled'] != false)
            .map((e) => e['id'].toString())
            .toSet();
        if (selectedId != null && !visibleIds.contains(selectedId)) {
          selectedId = HomeHub.sectionId;
          _sectionHistory.clear();
        } else {
          _sectionHistory.removeWhere((id) => !visibleIds.contains(id));
        }
      });
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'تعذر تحديث فهرس الأقسام، بقي العرض السابق محفوظًا: ${describeError(error)}')));
      }
      return false;
    } finally {
      if (mounted) setState(() => _refreshingSections = false);
    }
  }

  /// Sections of the last successful load; lets module screens open the global search.
  List<Map<String, dynamic>> _lastSections = const [];
  final HomeCatalogCache _catalogCache = HomeCatalogCache();

  /// A predictable escape route from every main section. Do not make users
  /// walk through a long back-stack just to reach their dashboard.
  void _goHome() {
    if (!mounted) return;
    if (selectedId == HomeHub.sectionId && _sectionHistory.isEmpty) return;
    setState(() {
      _sectionHistory.clear();
      selectedId = HomeHub.sectionId;
    });
  }

  Future<void> _showGlobalSearch(List<Map<String, dynamic>> sections) async {
    CatalogMatch? chosen;
    // Wait for the sheet to be completely dismissed before changing the
    // current section or pushing a child. No overlay remains above the page.
    await horizonShowBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => GlobalCommandPalette(
            sections: sections, onSelect: (result) => chosen = result));
    if (!mounted || chosen == null) return;
    final match = chosen!;
    _activateSection(match.sectionId);
    final child = match.child;
    if (child != null) await _openChild(match.section, child);
  }

  void _selectTab(int index) {
    const direct = ['section_01', 'section_02', 'section_03', 'section_07'];
    if (index == 4) {
      _shellKey.currentState?.openDrawer();
      return;
    }
    _activateSection(direct[index]);
  }

  /// A dedicated screen that already implements this menu entry, if any
  /// (see [HomeSectionLinks]); null keeps the generic records template.
  Widget? _linkedScreen(Map<String, dynamic> child) =>
      switch (HomeSectionLinks.forChild(child['id'])) {
        LinkedScreen.appearance =>
          AppearanceScreen(appearance: widget.appearance),
        LinkedScreen.libraryStorage => LibraryStudioScreen(
            store: widget.store,
            initialTab: HomeSectionLinks.libraryStorageTab),
        LinkedScreen.workspaceBackup => StudyWorkspace(
            store: widget.store, startAction: WorkspaceStartAction.backup),
        LinkedScreen.workspaceRestore => StudyWorkspace(
            store: widget.store, startAction: WorkspaceStartAction.restore),
        LinkedScreen.workspaceSync => StudyWorkspace(
            store: widget.store, startAction: WorkspaceStartAction.cloudSync),
        LinkedScreen.notifications => NotificationCenter(store: widget.store),
        LinkedScreen.notificationChannels => NotificationCenter(
            store: widget.store, initialTab: HomeSectionLinks.channelsTab),
        LinkedScreen.studyPlanner => StudyPlannerScreen(store: widget.store),
        LinkedScreen.mySecurity => CloudRequired(
            title: child['title'].toString(),
            builder: (_) => const FoundationMySecurityScreen()),
        LinkedScreen.institutionExams => CloudRequired(
            title: child['title'].toString(),
            builder: (_) => const AcademyExamDeskScreen()),
        LinkedScreen.quizRandom => ObjectiveQuizScreen(
            store: widget.store, practice: QuizPracticeMode.random),
        LinkedScreen.quizDifficulty => ObjectiveQuizScreen(
            store: widget.store, practice: QuizPracticeMode.difficulty),
        LinkedScreen.quizMistakes => ObjectiveQuizScreen(
            store: widget.store, practice: QuizPracticeMode.mistakes),
        LinkedScreen.quizRetry => ObjectiveQuizScreen(
            store: widget.store, practice: QuizPracticeMode.retry),
        LinkedScreen.projectTeams =>
          ProjectTrackerScreen(store: widget.store, focus: ProjectFocus.team),
        LinkedScreen.projectSubmissions => ProjectTrackerScreen(
            store: widget.store, focus: ProjectFocus.submissions),
        LinkedScreen.projectPeerReview => ProjectTrackerScreen(
            store: widget.store, focus: ProjectFocus.peerReview),
        LinkedScreen.projectSupervisorReview => ProjectTrackerScreen(
            store: widget.store, focus: ProjectFocus.supervisorReview),
        LinkedScreen.projectShowcase => ProjectTrackerScreen(
            store: widget.store, focus: ProjectFocus.showcase),
        LinkedScreen.appLockFingerprint =>
          AppLockScreen(store: widget.store, focus: AppLockFocus.fingerprint),
        LinkedScreen.appLockFace =>
          AppLockScreen(store: widget.store, focus: AppLockFocus.face),
        LinkedScreen.preferences => PreferencesHubScreen(
            store: widget.store, appearance: widget.appearance),
        LinkedScreen.community => CommunityHubScreen(
            store: widget.store,
            title: child['title'].toString(),
            focus: HomeSectionLinks.communityFocus[child['id']] ??
                CommunityFocus.forums,
            messagesBuilder: (_) => InstitutionScoped(
                title: 'الرسائل',
                builder: (_, id) => PrivateMessagesScreen(institutionId: id))),
        LinkedScreen.assistant => AssistantHubScreen(
            store: widget.store,
            title: child['title'].toString(),
            focus: HomeSectionLinks.assistantFocus[child['id']] ??
                AssistantFocus.conversations),
        LinkedScreen.appLanguage => AppInfoScreen(
            store: widget.store, initialTab: AppInfoScreen.languageTab),
        LinkedScreen.appSupport => AppInfoScreen(
            store: widget.store, initialTab: AppInfoScreen.supportTab),
        LinkedScreen.appAbout => AppInfoScreen(store: widget.store),
        LinkedScreen.recognition => InstitutionScoped(
            title: child['title'].toString(),
            builder: (_, id) => AcademyRecognitionScreen(institutionId: id)),
        LinkedScreen.participationWallet => InstitutionScoped(
            title: child['title'].toString(),
            builder: (_, id) =>
                AcademyParticipationWalletScreen(institutionId: id)),
        LinkedScreen.certificates => InstitutionScoped(
            title: child['title'].toString(),
            builder: (_, id) =>
                AcademyCompletionCertificateScreen(institutionId: id)),
        LinkedScreen.knowledgeMap => LearningGraphScreen(store: widget.store),
        LinkedScreen.activityLog => HomeModuleScreen(
            store: widget.store,
            appearance: widget.appearance,
            moduleId: 'section_01_item_06',
            title: child['title'].toString(),
            onSearch: () => _showGlobalSearch(_lastSections)),
        null => null,
      };

  Future<void> _openChild(
      Map<String, dynamic> section, Map<String, dynamic> child) async {
    if (_openingChild || !mounted) return;
    _openingChild = true;
    // Catalog only changes when explicitly edited. Do not reparse and rebuild
    // every section after visiting a lesson or closing a page.
    final catalogBefore = widget.store.read(SectionRepository.key);
    try {
      final academyIndex = int.tryParse(child['id'].toString().split('_').last);
      final motion = widget.appearance.motionPrefs;
      final routeFuture = Navigator.of(context).push(PageRouteBuilder<void>(
          transitionDuration:
              (kIsWeb || widget.appearance.performanceProfile == PerformanceProfile.smooth)
                  ? Duration.zero
                  : motion.duration,
          reverseTransitionDuration:
              (kIsWeb || widget.appearance.performanceProfile == PerformanceProfile.smooth)
                  ? Duration.zero
                  : motion.reverseDuration,
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              kIsWeb
                  ? child
                  : horizonTransition(motion, animation, child,
                      still: MediaQuery.disableAnimationsOf(context) ||
                          !PerformanceScope.of(context).animateEntrance),
          pageBuilder: (context, animation, secondaryAnimation) => HomeRouteKeys.isLearnerBoard(
                  section['id'], child['id'])
              ? LearnerDashboardScreen(
                  store: widget.store,
                  onSearch: () => _showGlobalSearch(_lastSections))
              : child['id'] == 'section_19_item_04'
                  ? SpacedReviewScreen(store: widget.store)
                  : const {
                      'section_21_item_03',
                      'section_21_item_04',
                      'section_21_item_05',
                      'section_21_item_06',
                      'section_21_item_02',
                      'section_21_item_08'
                    }.contains(child['id'])
                      ? ScienceLabScreen(
                          store: widget.store,
                          entryTitle: child['title']?.toString())
                      : child['kind'] == 'enterprise_workflow'
                          ? EnterpriseWorkbenchScreen(
                              store: widget.store,
                              module: child,
                              section: section,
                              canManage: _mayEditCatalog,
                              motion: widget.appearance.motion)
                          : const {'section_03_item_01', 'section_03_item_02'}.contains(child['id'])
                              ? MediaStudio(store: widget.store)
                              : child['id'] == 'section_03_item_08'
                                  ? OfflineStudyScreen(store: widget.store)
                                  : child['id'] == 'section_03_item_03'
                                      ? LocalFilesScreen(store: widget.store, pdfOnly: true)
                                      : child['id'] == 'section_03_item_05'
                                          ? LessonAttachmentsHubScreen(store: widget.store, canManage: _mayEditCatalog)
                                          : child['id'] == 'section_03_item_04'
                                              ? LessonPresentationScreen(store: widget.store)
                                              : section['id'] == HomeHub.sectionId && RegExp(r'^section_01_item_0[1-8]$').hasMatch(child['id'].toString())
                                                  ? HomeModuleScreen(store: widget.store, appearance: widget.appearance, moduleId: child['id'].toString(), title: child['title'].toString(), onSearch: () => _showGlobalSearch(_lastSections))
                                                  : child['id'] == 'section_03_item_06'
                                                      ? MediaViewingHistoryScreen(store: widget.store)
                                                      : child['id'] == 'section_03_item_07'
                                                          ? LearningHallScreen(store: widget.store)
                                                          : section['id'] == 'section_09'
                                                              ? NotificationCenter(store: widget.store, initialTab: HomeSectionLinks.notificationTabFor(child['id']))
                                                              : section['id'] == 'section_02' && academyIndex != null && academyIndex >= 1 && academyIndex <= 11
                                                                  ? CurriculumStudioScreen(store: widget.store, initialTab: academyIndex - 1, canEdit: _mayEditCatalog)
                                                                  : section['id'] == 'section_05' &&
                                                                          const {
                                                                            'section_05_item_01',
                                                                            'section_05_item_03',
                                                                            'section_05_item_04',
                                                                            'section_05_item_05',
                                                                            'section_05_item_06',
                                                                            'section_05_item_07',
                                                                            'section_05_item_08'
                                                                          }.contains(child['id'])
                                                                      ? LabWorkspaceScreen(
                                                                          store: widget.store,
                                                                          initialTab: const {
                                                                                'section_05_item_01': 0,
                                                                                'section_05_item_03': 1,
                                                                                'section_05_item_05': 2,
                                                                                'section_05_item_04': 3,
                                                                                'section_05_item_06': 3,
                                                                                'section_05_item_07': 4,
                                                                                'section_05_item_08': 5
                                                                              }[child['id']] ??
                                                                              0)
                                                                      : section['id'] == 'section_05' && child['id'] == 'section_05_item_02'
                                                                          ? NetworkLinkLabScreen(store: widget.store)
                                                                          : section['id'] == 'section_06' && const {'section_06_item_01', 'section_06_item_02', 'section_06_item_06'}.contains(child['id'])
                                                                              ? ObjectiveQuizScreen(store: widget.store, startWithBank: child['id'] == 'section_06_item_01')
                                                                              : section['id'] == 'section_04' && academyIndex != null && academyIndex >= 1 && academyIndex <= 10
                                                                                  ? KnowledgeStudioScreen(store: widget.store, initialTab: academyIndex - 1)
                                                                                  : section['id'] == 'section_13' && const {'section_13_item_01', 'section_13_item_02', 'section_13_item_07'}.contains(child['id'])
                                                                                      ? ProjectTrackerScreen(
                                                                                          store: widget.store,
                                                                                          initialTab: academyIndex == 7
                                                                                              ? 6
                                                                                              : academyIndex == 2
                                                                                                  ? 1
                                                                                                  : 0)
                                                                                      : section['id'] == 'section_07' && academyIndex != null && academyIndex >= 1 && academyIndex <= 9
                                                                                          ? LibraryStudioScreen(store: widget.store, initialTab: academyIndex - 1)
                                                                                          : section['id'] == 'section_08' && academyIndex != null && academyIndex >= 1 && academyIndex <= 10
                                                                                              ? AcademicCalendarScreen(store: widget.store, initialTab: academyIndex - 1)
                                                                                              : _linkedScreen(child) ?? SectionContentScreen(store: widget.store, sectionId: section['id'].toString(), childId: child['id'].toString(), title: child['title'].toString(), sectionKind: child['kind']?.toString(), accentColor: CatalogVisuals.color(child['color']) ?? CatalogVisuals.color(section['color']))));
      // Route is installed: subsequent navigation from that page is allowed.
      // The initial frame still guards against a duplicate double click.
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _openingChild = false);
      await routeFuture;
    } finally {
      _openingChild = false;
      if (mounted &&
          HomeNavigationPolicy.needsCatalogReload(
              catalogBefore, widget.store.read(SectionRepository.key))) {
        reload();
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: sectionsFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(
                appBar: AcademyAppBar(title: const Text('الأقسام'), actions: [
                  IconButton(
                      onPressed: reload,
                      tooltip: 'إعادة المحاولة',
                      icon: const Icon(Icons.refresh_rounded))
                ]),
                body: Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: SelectableText(
                            'تعذر تحميل الأقسام، ويمكن إعادة المحاولة دون حذف البيانات: ${describeError(snapshot.error)}'))));
          }
          if (!snapshot.hasData) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          _lastSections = _catalogCache.visible(snapshot.data!);
          final sections = _lastSections;
          if (sections.isEmpty) {
            return Scaffold(
                appBar: AcademyAppBar(title: const Text('الأكاديمية')),
                body: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('لا توجد أقسام ظاهرة؛ قد تكون جميعها مخفية.'),
                  const SizedBox(height: 12),
                  if (widget.offlineMode && !_localCatalogEditing)
                    OutlinedButton(
                        onPressed: _toggleLocalCatalogEditing,
                        child: const Text(
                            'تفعيل الإدارة المحلية لاستعادة الأقسام')),
                  if (_mayEditCatalog)
                    FilledButton(
                        onPressed: () async {
                          await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) =>
                                  CatalogManagerScreen(store: widget.store)));
                          if (mounted) reload();
                        },
                        child: const Text('إدارة الأقسام المخفية')),
                ])));
          }
          final selected =
              sections.where((s) => s['id'] == selectedId).firstOrNull ??
                  sections.first;
          if (!_startupLinkConsumed) {
            _startupLinkConsumed = true;
            if (kIsWeb && selected['id'] == HomeHub.sectionId) {
              final id = HomeDeepLink.homeChild(Uri.base.queryParameters);
              final rawChildren = selected['children'];
              final matching = id != null && rawChildren is List
                  ? rawChildren
                      .whereType<Map<String, dynamic>>()
                      .where((c) => c['id'] == id && c['enabled'] != false)
                      .firstOrNull
                  : null;
              if (matching != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _openChild(selected, matching);
                });
              }
            }
          }
          final wide = MediaQuery.sizeOf(context).width >= 850;
          final focused = HomeNavigationPolicy.shouldFocus(
              enabled: _focusSections,
              selectedId: selected['id'].toString(),
              homeId: HomeHub.sectionId);
          final roomy = MediaQuery.sizeOf(context).width >= 1180 && !focused;
          final content = _SectionDetails(
              store: widget.store,
              appearance: widget.appearance,
              onOpenChild: _openChild,
              section: selected,
              onAdd: _mayEditCatalog
                  ? () => _addChild(snapshot.data!, selected)
                  : null,
              onEdit: _mayEditCatalog
                  ? () => _renameSection(snapshot.data!, selected)
                  : null,
              onEditChild: _mayEditCatalog
                  ? (child) => _editChild(snapshot.data!, selected, child)
                  : null);
          const tabIds = [
            'section_01',
            'section_02',
            'section_03',
            'section_07'
          ];
          final tabIndex = tabIds.indexOf(selected['id'].toString());
          return PopScope(
              canPop: selected['id'] == HomeHub.sectionId &&
                  _sectionHistory.isEmpty,
              onPopInvokedWithResult: (didPop, result) {
                if (!didPop && mounted) _backToPreviousSection();
              },
              child: Scaffold(
                key: _shellKey,
                appBar: AcademyAppBar(
                    toolbarHeight: 68,
                    titleSpacing: wide ? 24 : 0,
                    title: roomy
                        ? Row(children: [
                            // The wordmark contains a Flexible label. Constrain its width
                            // before placing it next to search inside another Row.
                            const SizedBox(
                                width: 242,
                                child: AcademyWordmark(compact: false)),
                            const SizedBox(width: 26),
                            Expanded(
                                child: Semantics(
                              button: true,
                              label: 'البحث الشامل في الدروس والأقسام والأنظمة',
                              child: Tooltip(
                                message: 'البحث الشامل • Ctrl+K',
                                child: Material(
                                  color: Theme.of(context).colorScheme.surface,
                                  borderRadius:
                                      AcademyDesignMetrics.scaled(context, 17),
                                  child: InkWell(
                                    borderRadius: AcademyDesignMetrics.scaled(
                                        context, 17),
                                    onTap: () => _showGlobalSearch(sections),
                                    child: Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 440),
                                      height: 44,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                      decoration: BoxDecoration(
                                          borderRadius:
                                              AcademyDesignMetrics.scaled(
                                                  context, 17),
                                          border: Border.all(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                                  .withValues(alpha: .34))),
                                      child: Row(children: [
                                        Icon(Icons.search_rounded,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary),
                                        const SizedBox(width: 10),
                                        Expanded(
                                            child: Text(
                                                'ابحث عن درس أو موضوع أو اختبار...',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall)),
                                        Text('Ctrl+K',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall),
                                      ]),
                                    ),
                                  ),
                                ),
                              ),
                            )),
                          ])
                        : AcademyWordmark(compact: !wide),
                    bottom: const HorizonAppBarAccent(),
                    actions: [
                      if (wide && selected['id'] != HomeHub.sectionId)
                        IconButton(
                            tooltip: 'الرئيسية — العودة فورًا',
                            onPressed: _goHome,
                            icon: const Icon(Icons.home_rounded)),
                      if (wide &&
                          (_sectionHistory.isNotEmpty ||
                              selected['id'] != HomeHub.sectionId))
                        IconButton(
                            tooltip: 'الرجوع إلى القسم السابق',
                            onPressed: _backToPreviousSection,
                            icon: const Icon(Icons.arrow_forward_rounded)),
                      if (wide)
                        IconButton(
                            tooltip: _refreshingSections
                                ? 'جاري تحديث الأقسام'
                                : 'إعادة تحميل الأقسام من التخزين',
                            onPressed: _refreshingSections
                                ? null
                                : () async {
                                    final updated = await reload();
                                    if (updated && mounted) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                              content: Text(
                                                  'تم تحديث ${_lastSections.length} قسمًا من التخزين المحلي'),
                                              duration:
                                                  const Duration(seconds: 2)));
                                    }
                                  },
                            icon: _refreshingSections
                                ? const SizedBox(
                                    width: 19,
                                    height: 19,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.refresh_rounded)),
                      IconButton(
                          tooltip: 'البحث الشامل في الأقسام والأنظمة',
                          onPressed: () => _showGlobalSearch(sections),
                          icon: const Icon(Icons.search_rounded)),
                      if (widget.offlineMode && wide)
                        Tooltip(
                            message: _localCatalogEditing
                                ? 'إدارة محلية مؤقتة؛ ليست تفويضاً خادمياً'
                                : 'البيانات محلية؛ الإدارة تحتاج إلى تفعيل صريح',
                            child: Chip(
                                label: Text(_localCatalogEditing
                                    ? 'إدارة محلية'
                                    : 'وضع محلي'))),
                      if (wide)
                        IconButton(
                            tooltip: _focusSections
                                ? 'إظهار التنقل الدائم'
                                : 'تفعيل وضع التركيز',
                            onPressed:
                                _focusSaving ? null : _toggleSectionFocus,
                            icon: Icon(_focusSections
                                ? Icons.view_sidebar_outlined
                                : Icons.fullscreen_rounded)),
                      if (wide && !focused)
                        IconButton(
                            tooltip: _compactNavigation
                                ? 'توسيع القائمة الجانبية'
                                : 'تصغير القائمة الجانبية',
                            onPressed: _navPreferenceBusy
                                ? null
                                : _toggleNavigationDensity,
                            icon: Icon(_compactNavigation
                                ? Icons.menu_open_rounded
                                : Icons.menu_rounded)),
                      if (roomy)
                        IconButton(
                            tooltip: 'لوحة الطالب',
                            icon: const Icon(Icons.space_dashboard_outlined),
                            onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => LearnerDashboardScreen(
                                        store: widget.store,
                                        onSearch: () =>
                                            _showGlobalSearch(sections))))),
                      if (roomy)
                        IconButton(
                            tooltip: 'المظهر والألوان',
                            icon: const Icon(Icons.palette_outlined),
                            onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => AppearanceScreen(
                                        appearance: widget.appearance)))),
                      if (roomy)
                        IconButton(
                            tooltip: 'البحث والتقارير',
                            icon: const Icon(Icons.manage_search_outlined),
                            onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => CatalogInsightsScreen(
                                        store: widget.store)))),
                      if (roomy && _mayEditCatalog)
                        IconButton(
                            tooltip: 'إدارة وتصميم الأقسام',
                            icon:
                                const Icon(Icons.dashboard_customize_outlined),
                            onPressed: () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => CatalogManagerScreen(
                                          store: widget.store)));
                              if (mounted) reload();
                            }),
                      PopupMenuButton<String>(
                        tooltip: 'القائمة الذكية — أدوات الأكاديمية',
                        icon: const Icon(Icons.apps_rounded),
                        position: PopupMenuPosition.under,
                        offset: const Offset(0, 10),
                        constraints: BoxConstraints(
                            minWidth: 288,
                            maxWidth: AcademyPremiumMenu.width,
                            maxHeight: MediaQuery.sizeOf(context).height * .78),
                        onSelected: (selectedAction) async {
                          final catalogBefore =
                              widget.store.read(SectionRepository.key);
                          switch (selectedAction) {
                            case 'focus':
                              await _toggleSectionFocus();
                              break;
                            case 'refresh':
                              await reload();
                              break;
                            case 'home':
                              _goHome();
                              break;
                            case 'back':
                              _backToPreviousSection();
                              break;
                            case 'account':
                              await horizonShowBottomSheet<void>(
                                  context: context,
                                  builder: (_) => SafeArea(
                                      child: Padding(
                                          padding: const EdgeInsets.all(24),
                                          child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children:
                                                  widget.accountActions))));
                              break;
                            case 'enterprise':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => ProjectControlScreen(
                                          store: widget.store)));
                              break;
                            case 'portfolio':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => EnterprisePortfolioScreen(
                                          store: widget.store,
                                          canManage: _mayEditCatalog,
                                          onOpenModule: _openChild)));
                              break;
                            case 'day':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeJourneyScreen(
                                          store: widget.store)));
                              break;
                            case 'goals':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeGoalsScreen(
                                          store: widget.store)));
                              break;
                            case 'resume':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeResumeScreen(
                                          store: widget.store)));
                              break;
                            case 'doctor':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeDoctorScreen(
                                          store: widget.store)));
                              break;
                            case 'dashboard':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => LearnerDashboardScreen(
                                          store: widget.store,
                                          onSearch: () =>
                                              _showGlobalSearch(sections))));
                              break;
                            case 'performance_toggle':
                              await widget.appearance.update(
                                  renderingProfile:
                                      widget.appearance.performanceProfile ==
                                              PerformanceProfile.smooth
                                          ? PerformanceProfile.balanced
                                          : PerformanceProfile.smooth);
                              break;
                            case 'performance':
                              await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const PerformanceDiagnosticsScreen()));
                              break;
                            case 'appearance':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => AppearanceScreen(
                                          appearance: widget.appearance)));
                              break;
                            case 'assessments':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => AssessmentInsightsScreen(
                                          store: widget.store)));
                              break;
                            case 'graph':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => LearningGraphScreen(
                                          store: widget.store)));
                              break;
                            case 'workspace':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          StudyWorkspace(store: widget.store)));
                              break;
                            case 'catalog_reports':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => CatalogInsightsScreen(
                                          store: widget.store)));
                              break;
                            case 'theme':
                              widget.onToggleTheme();
                              break;
                            case 'local_catalog':
                              await _toggleLocalCatalogEditing();
                              break;
                            case 'admin':
                              if (_mayEditCatalog) {
                                await Navigator.of(context).push(
                                    MaterialPageRoute(
                                        builder: (_) => CatalogManagerScreen(
                                            store: widget.store)));
                                if (mounted) reload();
                              }
                              break;
                            case 'add':
                              if (_mayEditCatalog) {
                                await _addSection(snapshot.data!);
                              }
                              break;
                          }
                          if (mounted &&
                              HomeNavigationPolicy.needsCatalogReload(
                                  catalogBefore,
                                  widget.store.read(SectionRepository.key))) {
                            reload();
                          }
                        },
                        itemBuilder: (_) => [
                          AcademyPremiumMenu.section<String>(
                              'التنقل السريع', Icons.bolt_rounded),
                          if (!wide) ...[
                            AcademyPremiumMenu.action<String>('refresh',
                                'تحديث الأقسام', Icons.refresh_rounded),
                            AcademyPremiumMenu.action<String>(
                                'focus',
                                _focusSections
                                    ? 'إظهار التنقل الدائم'
                                    : 'تفعيل وضع التركيز',
                                Icons.fullscreen_rounded),
                            if (selected['id'] != HomeHub.sectionId)
                              AcademyPremiumMenu.action<String>('home',
                                  'العودة إلى الرئيسية', Icons.home_rounded),
                            if (selected['id'] != HomeHub.sectionId)
                              AcademyPremiumMenu.action<String>('back',
                                  'القسم السابق', Icons.arrow_forward_rounded),
                          ],
                          if (!roomy && widget.accountActions.isNotEmpty)
                            AcademyPremiumMenu.action<String>(
                                'account',
                                'الحساب وتسجيل الخروج',
                                Icons.account_circle_outlined,
                                description: 'إعدادات الملف والحساب'),
                          if (!roomy) ...[
                            AcademyPremiumMenu.action<String>('dashboard',
                                'لوحة الطالب', Icons.space_dashboard_rounded,
                                description: 'رحلتك ومؤشراتك التعليمية'),
                            AcademyPremiumMenu.action<String>(
                                'appearance',
                                'استوديو المظهر والألوان',
                                Icons.palette_outlined,
                                description: 'تغيير ألوان الأكاديمية'),
                          ],
                          AcademyPremiumMenu.action<String>(
                              'day', 'يومي الدراسي الذكي', Icons.today_outlined,
                              description: 'خطة اليوم وأنشطة الدراسة'),
                          AcademyPremiumMenu.action<String>(
                              'goals', 'الأهداف التعليمية', Icons.flag_outlined,
                              description: 'تقدم أهدافك التعليمية'),
                          AcademyPremiumMenu.action<String>(
                              'resume',
                              'متابعة المحتوى',
                              Icons.play_circle_outline_rounded,
                              description: 'أكمل دراستك من حيث توقفت'),
                          AcademyPremiumMenu.section<String>(
                              'التحليلات والأدوات', Icons.insights_rounded),
                          AcademyPremiumMenu.action<String>('performance',
                              'مركز الأداء والسلاسة', Icons.speed_rounded,
                              description: 'قياس التمرير والتنقل على الجهاز'),
                          AcademyPremiumMenu.action<String>(
                              'performance_toggle',
                              widget.appearance.performanceProfile ==
                                      PerformanceProfile.smooth
                                  ? 'الانتقال إلى عرض متوازن'
                                  : 'تفعيل وضع الانسيابية',
                              Icons.auto_fix_high_rounded,
                              description: 'موازنة المؤثرات مع استجابة الجهاز'),
                          AcademyPremiumMenu.action<String>(
                              'doctor',
                              'فحص صحة البيانات',
                              Icons.health_and_safety_outlined,
                              description: 'التحقق من سلامة المحتوى'),
                          AcademyPremiumMenu.action<String>('assessments',
                              'تحليل التقييمات', Icons.analytics_outlined,
                              description: 'النتائج ومراجعة الأخطاء'),
                          AcademyPremiumMenu.action<String>('graph',
                              'خريطة المعرفة', Icons.account_tree_outlined,
                              description: 'العلاقات بين المهارات'),
                          AcademyPremiumMenu.action<String>('workspace',
                              'مركز العلوم والأعمال', Icons.science_outlined,
                              description: 'المشاريع والأدوات المتقدمة'),
                          AcademyPremiumMenu.action<String>(
                              'catalog_reports',
                              'البحث الموحد والتقارير',
                              Icons.manage_search_rounded,
                              description: 'بحث شامل في جميع الأقسام'),
                          AcademyPremiumMenu.section<String>(
                              'المظهر والإدارة', Icons.settings_outlined),
                          AcademyPremiumMenu.action<String>('theme',
                              'تغيير الوضع الليلي', Icons.dark_mode_outlined,
                              description: 'تبديل المظهر الفاتح والداكن'),
                          AcademyPremiumMenu.action<String>(
                              'enterprise',
                              'قيادة التنفيذ — المراحل العشر',
                              Icons.account_balance_outlined,
                              description: 'متابعة مراحل تطوير المنصة'),
                          AcademyPremiumMenu.action<String>('portfolio',
                              'محفظة 270 نظامًا', Icons.view_module_outlined,
                              description: 'حالة الأنظمة ونسب التنفيذ'),
                          if (widget.offlineMode)
                            AcademyPremiumMenu.action<String>(
                                'local_catalog',
                                _localCatalogEditing
                                    ? 'إيقاف الإدارة المحلية'
                                    : 'تفعيل الإدارة المحلية',
                                Icons.tune_rounded,
                                description: 'التحكم المحلي في الأقسام'),
                          if (_mayEditCatalog) ...[
                            const PopupMenuDivider(),
                            AcademyPremiumMenu.action<String>(
                                'admin',
                                'إدارة وترتيب الأقسام',
                                Icons.dashboard_customize_outlined,
                                description: 'التحكم في فهرس الأكاديمية'),
                            AcademyPremiumMenu.action<String>('add',
                                'إضافة قسم رئيسي', Icons.add_box_outlined,
                                description: 'إضافة قسم جديد',
                                accent: Colors.teal),
                          ],
                        ],
                      ),
                      if (roomy) ...widget.accountActions,
                    ]),
                body: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.keyK,
                          control: true): () => _showGlobalSearch(sections),
                      const SingleActivator(LogicalKeyboardKey.keyK,
                          meta: true): () => _showGlobalSearch(sections),
                      const SingleActivator(LogicalKeyboardKey.home, alt: true):
                          _goHome,
                      const SingleActivator(LogicalKeyboardKey.escape): () {
                        if (selected['id'] != HomeHub.sectionId) {
                          _backToPreviousSection();
                        }
                      },
                      const SingleActivator(LogicalKeyboardKey.arrowLeft,
                          alt: true): () {
                        if (selected['id'] != HomeHub.sectionId) {
                          _backToPreviousSection();
                        }
                      },
                    },
                    child: Focus(
                        autofocus: true,
                        child: wide
                            ? Row(children: [
                                if (!focused)
                                  SizedBox(
                                      width: _compactNavigation
                                          ? 82
                                          : MediaQuery.sizeOf(context).width >=
                                                  1300
                                              ? 266
                                              : 245,
                                      child: CatalogNavigation(
                                          store: widget.store,
                                          appearance: widget.appearance,
                                          sections: sections,
                                          selectedId: selected['id'].toString(),
                                          compact: _compactNavigation,
                                          onSelected: _activateSection,
                                          onOpenChild: (section, child) =>
                                              _openChild(section, child))),
                                if (!focused) const VerticalDivider(width: 1),
                                Expanded(
                                    key: const ValueKey(
                                        'active-section-content'),
                                    child: RepaintBoundary(
                                        child: KeyedSubtree(
                                            key: ValueKey(
                                                '${selected['id']}-$_catalogRevision'),
                                            child: content)))
                              ])
                            : RepaintBoundary(
                                child: KeyedSubtree(
                                    key: ValueKey(
                                        '${selected['id']}-$_catalogRevision'),
                                    child: content)))),
                // A permanently visible escape hatch for users who navigate deep
                // into a large catalogue and do not want to traverse its history.
                floatingActionButton: selected['id'] == HomeHub.sectionId
                    ? null
                    : FloatingActionButton.small(
                        heroTag: 'catalog-return-home',
                        tooltip: 'العودة مباشرة إلى الرئيسية',
                        onPressed: _goHome,
                        child: const Icon(Icons.home_rounded)),
                floatingActionButtonLocation:
                    FloatingActionButtonLocation.startFloat,
                drawer: wide && !focused
                    ? null
                    : Drawer(
                        child: SafeArea(
                            child: CatalogNavigation(
                                store: widget.store,
                                appearance: widget.appearance,
                                sections: sections,
                                selectedId: selected['id'].toString(),
                                onSelected: _selectFromDrawer,
                                onOpenChild: _openChildFromDrawer))),
                bottomNavigationBar: wide || focused
                    ? null
                    : NavigationBar(
                        height: 74,
                        labelBehavior:
                            NavigationDestinationLabelBehavior.alwaysShow,
                        selectedIndex: tabIndex < 0 ? 4 : tabIndex,
                        onDestinationSelected: _selectTab,
                        destinations: [
                            const NavigationDestination(
                                icon: Icon(Icons.space_dashboard_outlined),
                                selectedIcon:
                                    Icon(Icons.space_dashboard_rounded),
                                label: 'الرئيسية'),
                            const NavigationDestination(
                                icon: Icon(Icons.school_outlined),
                                selectedIcon: Icon(Icons.school_rounded),
                                label: 'الأكاديمية'),
                            NavigationDestination(
                                icon: const AcademyBrandMark(
                                    size: 26, showBackground: false),
                                selectedIcon: Container(
                                    width: 41,
                                    height: 41,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .secondary,
                                            width: 1.4),
                                        boxShadow: [
                                          BoxShadow(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .secondary
                                                  .withValues(alpha: .19),
                                              blurRadius: 15)
                                        ]),
                                    child: const AcademyBrandMark(
                                        size: 33, showBackground: false)),
                                label: 'التعلم'),
                            const NavigationDestination(
                                icon: Icon(Icons.local_library_outlined),
                                selectedIcon: Icon(Icons.local_library_rounded),
                                label: 'المكتبة'),
                            const NavigationDestination(
                                icon: Icon(Icons.grid_view_outlined),
                                selectedIcon: Icon(Icons.grid_view_rounded),
                                label: 'الكل'),
                          ]),
              ));
        },
      );
  Future<String?> _askTitle(String heading) async {
    final controller = TextEditingController();
    final value = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: Text(heading),
                content: TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'الاسم')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () =>
                          Navigator.pop(ctx, controller.text.trim()),
                      child: const Text('حفظ'))
                ])));
    controller.dispose();
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> _addSection(List<Map<String, dynamic>> sections) async {
    final title = await _askTitle('قسم رئيسي جديد');
    if (title == null) return;
    final id = 'custom_${DateTime.now().microsecondsSinceEpoch}';
    final updated = [
      ...sections,
      {
        'id': id,
        'title': title,
        'icon': 'folder',
        'order': sections.length,
        'enabled': true,
        'children': <Map<String, dynamic>>[]
      }
    ];
    await repository.save(updated);
    selectedId = id;
    reload();
  }

  Future<void> _addChild(
      List<Map<String, dynamic>> sections, Map<String, dynamic> section) async {
    final title = await _askTitle('قسم فرعي جديد');
    if (title == null) return;
    final children = List<Map<String, dynamic>>.from(
        (section['children'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map)));
    children.add({
      'id': 'child_${DateTime.now().microsecondsSinceEpoch}',
      'title': title,
      'enabled': true,
      'order': children.length
    });
    final updated = sections
        .map((s) => s['id'] == section['id'] ? {...s, 'children': children} : s)
        .toList();
    await repository.save(updated);
    reload();
  }

  Future<void> _editChild(List<Map<String, dynamic>> sections,
      Map<String, dynamic> section, Map<String, dynamic> child) async {
    final title = await _askTitle('إعادة تسمية القسم الفرعي');
    if (title == null) return;
    final children = (section['children'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final index = children.indexWhere((e) => e['id'] == child['id']);
    if (index < 0) return;
    children[index]['title'] = title;
    await repository.save(sections
        .map((s) => s['id'] == section['id'] ? {...s, 'children': children} : s)
        .toList());
    reload();
  }

  Future<void> _renameSection(
      List<Map<String, dynamic>> sections, Map<String, dynamic> section) async {
    final title = await _askTitle('تغيير اسم القسم');
    if (title == null) return;
    final updated = sections
        .map((s) => s['id'] == section['id'] ? {...s, 'title': title} : s)
        .toList();
    await repository.save(updated);
    reload();
  }
}

/// Reusable design system for all 32 main sections and their child systems.
/// Section identity, color and layout are sourced from the persisted catalog.
class _SectionDetails extends StatefulWidget {
  const _SectionDetails(
      {required this.store,
      required this.appearance,
      required this.onOpenChild,
      required this.section,
      required this.onAdd,
      required this.onEdit,
      required this.onEditChild});
  final LocalStore store;
  final Appearance appearance;
  final Future<void> Function(Map<String, dynamic>, Map<String, dynamic>)
      onOpenChild;
  final Map<String, dynamic> section;
  final VoidCallback? onAdd;
  final VoidCallback? onEdit;
  final ValueChanged<Map<String, dynamic>>? onEditChild;
  @override
  State<_SectionDetails> createState() => _SectionDetailsState();
}

class _SectionDetailsState extends State<_SectionDetails> {
  final ScrollController _scroll = ScrollController();
  Timer? _searchDebounce;
  final TextEditingController _sectionSearchController =
      TextEditingController();
  void _scheduleQuery(String next) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted && query != next) setState(() => query = next);
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _sectionSearchController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _explore() {
    if (!_scroll.hasClients) return;
    final extent = _scroll.position.maxScrollExtent;
    final target = extent < 520 ? extent : 520.0;
    if (!DesignTokens.animate(context, preference: widget.appearance.motion)) {
      _scroll.jumpTo(target);
      return;
    }
    _scroll.animateTo(target,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic);
  }

  String query = '';
  SectionViewOptions viewOptions = const SectionViewOptions();
  String? viewError;
  bool savingView = false;
  SectionViewOptions? _previousSavedView;
  bool _systemMapExpanded = false;
  // Keep preprocessed catalog cards between local UI updates (search, hover,
  // expansion, theme refresh). Only rebuild when the section or sorting changes.
  Map<String, dynamic>? _childrenSection;
  String? _childrenSortOrder;
  List<Map<String, dynamic>> _orderedChildren = const [];

  List<Map<String, dynamic>> _sectionChildren() {
    final section = widget.section;
    if (identical(section, _childrenSection) &&
        _childrenSortOrder == viewOptions.sortOrder) {
      return _orderedChildren;
    }
    final raw = section['children'];
    final children = raw is List
        ? raw
            .whereType<Map>()
            .where((e) => e['enabled'] != false)
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    children.sort((a, b) => ((a['order'] as num?)?.toInt() ?? 0)
        .compareTo((b['order'] as num?)?.toInt() ?? 0));
    if (viewOptions.sortOrder == 'title') {
      children.sort(
          (a, b) => a['title'].toString().compareTo(b['title'].toString()));
    } else if (viewOptions.sortOrder == 'reverse') {
      children.sort(
          (a, b) => b['title'].toString().compareTo(a['title'].toString()));
    }
    _childrenSection = section;
    _childrenSortOrder = viewOptions.sortOrder;
    _orderedChildren = children;
    return children;
  }

  @override
  void initState() {
    super.initState();
    _readView();
  }

  @override
  void didUpdateWidget(covariant _SectionDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section['id'] != widget.section['id'] ||
        oldWidget.store != widget.store) {
      query = '';
      _searchDebounce?.cancel();
      _sectionSearchController.clear();
      _systemMapExpanded = false;
      _previousSavedView = null;
      _readView();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  void _readView() {
    try {
      viewOptions = SectionViewPreferences.read(
          widget.store.readRecords(SectionViewPreferences.key),
          widget.section['id'].toString());
      viewError = null;
    } catch (e) {
      viewError =
          'تعذر تحميل تخصيص القسم؛ لم تُستبدل البيانات: ${describeError(e)}';
    }
  }

  Future<void> _saveView(SectionViewOptions next) async {
    if (savingView || viewError != null) {
      throw StateError('التخصيص غير متاح حاليًا');
    }
    final before = viewOptions;
    // Users see the new layout at once, even while IndexedDB is writing.
    setState(() {
      savingView = true;
      viewOptions = next;
    });
    try {
      final raw = widget.store.read(SectionViewPreferences.key);
      final rows = widget.store.readRecords(SectionViewPreferences.key);
      final current =
          SectionViewPreferences.read(rows, widget.section['id'].toString());
      if (!current.sameAs(before)) {
        throw StateError('تم تغيير تخصيص القسم في نافذة أخرى، أعد تحميله');
      }
      await widget.store.writeRecordsBatch({
        SectionViewPreferences.key: SectionViewPreferences.upsert(
            rows, widget.section['id'].toString(), next)
      }, expectedRaw: {
        SectionViewPreferences.key: raw
      });
      if (mounted) setState(() => _previousSavedView = before);
    } catch (e) {
      if (mounted) {
        setState(() => viewOptions = before);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'تعذر حفظ تخطيط القسم، استُعيد العرض السابق: ${describeError(e)}')));
      }
      rethrow;
    } finally {
      if (mounted) setState(() => savingView = false);
    }
  }

  Future<void> _undoSavedView() async {
    final previous = _previousSavedView;
    if (previous == null || savingView) return;
    try {
      await _saveView(previous);
    } catch (_) {/* The guarded save displays its own error. */}
  }

  Future<void> _openViewDesigner() async {
    if (savingView || viewError != null) return;
    await showDialog<void>(
        context: context,
        builder: (ctx) => SectionViewDesigner(
            sectionTitle: widget.section['title']?.toString() ?? 'القسم',
            initial: viewOptions,
            onSave: _saveView,
            systemNames: (widget.section['children'] as List)
                .whereType<Map>()
                .where((e) => e['enabled'] != false)
                .map((e) => e['title']?.toString() ?? 'نظام تعليمي')
                .take(6)
                .toList()));
  }

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    final style = SectionStyle.normalize(section);
    final density = viewOptions.density == 'inherit'
        ? style['density'] as String
        : viewOptions.density;
    final spacing = SectionStyle.verticalSpace(density);
    final textScale = style['textScale'] as double;
    final effectiveLayout = viewOptions.layout == 'inherit'
        ? style['layout'] as String
        : viewOptions.layout;
    final columnSetting =
        viewOptions.columns == 0 ? style['columns'] : viewOptions.columns;
    final showDetails = viewOptions.showDetails;
    final children = _sectionChildren();
    final normalizedQuery = query.trim().toLowerCase();
    final filtered = normalizedQuery.isEmpty
        ? children
        : children
            .where((c) =>
                c['title'].toString().toLowerCase().contains(normalizedQuery) ||
                (c['description'] ?? '')
                    .toString()
                    .toLowerCase()
                    .contains(normalizedQuery))
            .toList();
    final theme = Theme.of(context);
    final primary =
        CatalogVisuals.color(section['color']) ?? theme.colorScheme.primary;
    // Keep heavy section cards and data previews lazy. Previously all sections,
    // even those far below the fold, were built on every navigation click.
    final panels = <Widget>[
      if (viewOptions.showHero) ...[
        Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1260),
                child: AcademyHero(
                    title: section['title'].toString(),
                    description: section['description']?.toString() ?? '',
                    moduleCount: children.length,
                    accent: primary,
                    secondaryAccent:
                        CatalogVisuals.color(style['secondaryColor']),
                    headerStyle: style['headerStyle'] as String,
                    cornerRadius: style['cornerRadius'] as int,
                    textScale: style['textScale'] as double,
                    onExplore: _explore))),
        SizedBox(height: spacing),
      ],
      // What the learner needs now (next lesson, due work) comes before the
      // map of systems, which is reference material.
      if (section['id'] == HomeHub.sectionId) ...[
        _HomePreview(store: widget.store, appearance: widget.appearance),
        SizedBox(height: spacing),
      ],
      // Lazily instantiate the potentially expensive topology only on demand.
      // Previously every section switch laid out its complete graph eagerly.
      if (children.isNotEmpty && viewOptions.showMap) ...[
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () =>
                  setState(() => _systemMapExpanded = !_systemMapExpanded),
              icon: Icon(_systemMapExpanded
                  ? Icons.account_tree_rounded
                  : Icons.hub_outlined),
              label: Text(_systemMapExpanded
                  ? 'إخفاء خريطة الأنظمة'
                  : 'عرض خريطة الأنظمة'),
            )),
        if (_systemMapExpanded)
          SectionSystemMap(
              section: section,
              children: children,
              onOpen: (child) {
                widget.onOpenChild(section, child);
              }),
        SizedBox(height: spacing),
      ],
      Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.onEdit != null)
              OutlinedButton.icon(
                  onPressed: widget.onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('تعديل القسم')),
            if (widget.onAdd != null)
              FilledButton.tonalIcon(
                  onPressed: widget.onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة نظام فرعي')),
            FilterChip(
                label: const Text('أوصاف تفصيلية'),
                selected: showDetails,
                onSelected: viewError != null || savingView
                    ? null
                    : (value) =>
                        _saveView(viewOptions.copyWith(showDetails: value))),
            FilledButton.tonalIcon(
                onPressed:
                    savingView || viewError != null ? null : _openViewDesigner,
                icon: const Icon(Icons.dashboard_customize_rounded),
                label: const Text('استوديو تخصيص القسم')),
            if (_previousSavedView != null)
              OutlinedButton.icon(
                  onPressed: savingView ? null : _undoSavedView,
                  icon: const Icon(Icons.undo_rounded),
                  label: const Text('التراجع عن آخر تخصيص محفوظ')),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: 'grid',
                    icon: Icon(Icons.grid_view_outlined),
                    label: Text('شبكة')),
                ButtonSegment(
                    value: 'list',
                    icon: Icon(Icons.view_agenda_outlined),
                    label: Text('قائمة')),
              ],
              selected: {effectiveLayout},
              onSelectionChanged: savingView || viewError != null
                  ? null
                  : (selected) =>
                      _saveView(viewOptions.copyWith(layout: selected.first)),
            ),
            Tooltip(
                message:
                    'اضغط لتبديل شبكة البطاقات والقائمة. الكثافة الحالية: ${SectionStyle.label(density)}',
                child: ActionChip(
                    avatar: const Icon(Icons.view_quilt_outlined, size: 17),
                    label: Text(
                        '${SectionStyle.label(effectiveLayout)} · ${SectionStyle.label(density)}'),
                    onPressed: savingView || viewError != null
                        ? null
                        : () => _saveView(viewOptions.copyWith(
                            layout:
                                effectiveLayout == 'grid' ? 'list' : 'grid')))),
            if (viewError != null) ...[
              Text(viewError!,
                  style: TextStyle(color: theme.colorScheme.error)),
              OutlinedButton.icon(
                  onPressed: () => setState(_readView),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة تحميل العرض')),
            ],
          ]),
      SizedBox(height: spacing),
      if (viewOptions.showSearch)
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: _sectionSearchController,
            decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: 'ابحث في أقسام ${section['title']}',
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchDebounce?.cancel();
                          _sectionSearchController.clear();
                          setState(() => query = '');
                        })),
            onChanged: _scheduleQuery),
      SizedBox(height: spacing),
      if (filtered.isEmpty)
        HorizonEmptyState(
            icon: Icons.search_off_outlined,
            title: 'لا توجد أقسام مطابقة للبحث.'),
    ];
    // One viewport owns the scrolling. A nested shrinkWrap GridView forced
    // Flutter to lay out many offscreen cards on each section switch.
    // SliverGrid.builder instead creates visible children on demand.
    return CustomScrollView(
      key: PageStorageKey<String>('academy-section-${section['id']}'),
      scrollCacheExtent: const ScrollCacheExtent.pixels(160),
      controller: _scroll,
      slivers: [
        SliverPadding(
            padding: EdgeInsets.fromLTRB(
                MediaQuery.sizeOf(context).width < 600 ? 14 : 25,
                22,
                MediaQuery.sizeOf(context).width < 600 ? 14 : 25,
                0),
            sliver: SliverList.builder(
                itemCount: panels.length,
                itemBuilder: (context, index) => panels[index])),
        if (filtered.isNotEmpty)
          SliverPadding(
              padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width < 600 ? 14 : 25,
                  0,
                  MediaQuery.sizeOf(context).width < 600 ? 14 : 25,
                  22),
              sliver:
                  SliverLayoutBuilder(builder: (context, sliverConstraints) {
                final available = sliverConstraints.crossAxisExtent;
                final isList = effectiveLayout == 'list';
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final maxColumns = scale >= 1.6
                    ? (available ~/ 280).clamp(1, 4)
                    : (available ~/ 225).clamp(1, 4);
                final count = isList
                    ? 1
                    : SectionStyle.effectiveColumns(available, columnSetting)
                        .clamp(1, maxColumns)
                        .toInt();
                final cardHeight = SectionStyle.cardHeight(density) *
                        (textScale > 1 ? textScale : 1) +
                    (showDetails ? 10 : -12);
                // Guarantee a tappable, readable minimum height even with Ultra density
                // or large system font scaling on compact phones.
                final extent = (isList ? cardHeight * .82 : cardHeight) *
                    (scale > 1 ? scale.clamp(1.0, 2.0) : 1.0);
                final safeExtent =
                    extent.clamp(isList ? 112.0 : 128.0, 410.0).toDouble();
                return SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: count,
                        mainAxisExtent: safeExtent,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: spacing),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final child = filtered[index];
                      final ownStyle =
                          SectionStyle.normalize({...style, ...child});
                      final color =
                          CatalogVisuals.color(child['color']) ?? primary;
                      final icon = CatalogVisuals.forEntry(child,
                          parentId: section['id'].toString());
                      final colorMode = ownStyle['cardStyle'];
                      final bg = colorMode == 'tinted'
                          ? color.withValues(
                              alpha: theme.brightness == Brightness.dark
                                  ? .19
                                  : .09)
                          : null;
                      return HorizonMotionSurface(
                          accent: color,
                          radius: viewOptions.cardShape == 'square'
                              ? 7
                              : viewOptions.cardShape == 'soft'
                                  ? 28
                                  : (ownStyle['cornerRadius'] as int)
                                      .toDouble(),
                          motion: widget.appearance.motion &&
                              viewOptions.animateCards,
                          tooltip: CatalogHelp.forEntry(child),
                          child: HorizonPanel(
                            padding: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            elevation: colorMode == 'soft' ? 2 : 0,
                            color: bg,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                    viewOptions.cardShape == 'square'
                                        ? 7
                                        : viewOptions.cardShape == 'soft'
                                            ? 28
                                            : (ownStyle['cornerRadius'] as int)
                                                .toDouble()),
                                side: colorMode == 'outlined'
                                    ? BorderSide(
                                        color: color.withValues(alpha: .38),
                                        width: 1.4)
                                    : BorderSide(
                                        color: color.withValues(alpha: .10))),
                            child: InkWell(
                                onLongPress: widget.onEditChild == null
                                    ? null
                                    : () => widget.onEditChild!(child),
                                onTap: () async {
                                  await widget.onOpenChild(section, child);
                                },
                                child: Padding(
                                    padding: EdgeInsets.all(density == 'ultra'
                                        ? 9.0
                                        : (ownStyle['cardPadding'] as int)
                                            .toDouble()),
                                    child: Row(children: [
                                      Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                  begin: Alignment.topRight,
                                                  end: Alignment.bottomLeft,
                                                  colors: [
                                                    color.withValues(
                                                        alpha: .28),
                                                    color.withValues(alpha: .08)
                                                  ]),
                                              border: Border.all(
                                                  color: color.withValues(
                                                      alpha: .25)),
                                              borderRadius:
                                                  AcademyDesignMetrics.scaled(
                                                      context, 14)),
                                          child: Icon(icon,
                                              color: color,
                                              size:
                                                  (ownStyle['iconSize'] as int)
                                                      .toDouble())),
                                      const SizedBox(width: 12),
                                      Expanded(
                                          child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text(child['title'].toString(),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme.titleMedium
                                                    ?.copyWith(
                                                        fontSize: (theme
                                                                    .textTheme
                                                                    .titleMedium
                                                                    ?.fontSize ??
                                                                16) *
                                                            (ownStyle[
                                                                    'textScale']
                                                                as double),
                                                        fontWeight:
                                                            FontWeight.w700)),
                                            if (showDetails) ...[
                                              const SizedBox(height: 5),
                                              Text(
                                                  child['description']
                                                              ?.toString()
                                                              .trim()
                                                              .isNotEmpty ==
                                                          true
                                                      ? child['description']
                                                          .toString()
                                                      : _homeDescriptions[
                                                              child['id']] ??
                                                          'فتح مساحة العمل والتفاصيل',
                                                  maxLines: density == 'ultra'
                                                      ? 1
                                                      : 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                          fontSize: (theme
                                                                      .textTheme
                                                                      .bodySmall
                                                                      ?.fontSize ??
                                                                  12) *
                                                              (ownStyle[
                                                                      'textScale']
                                                                  as double))),
                                            ],
                                          ])),
                                      const Icon(Icons.chevron_left_rounded),
                                    ]))),
                          ));
                    });
              })),
      ],
    );
  }
}

/// Memoizes decoded sources and aggregates independently of the global
/// LocalStore revision. Saving a reminder or a theme must not parse the study
/// plan and recalculate all charts while the user is scrolling.
class _HomePreview extends StatefulWidget {
  const _HomePreview({required this.store, required this.appearance});
  final LocalStore store;
  final Appearance appearance;
  @override
  State<_HomePreview> createState() => _HomePreviewState();
}

class _HomePreviewSnapshot {
  const _HomePreviewSnapshot(
      {required this.issues,
      required this.premium,
      required this.currentWeek,
      required this.previousWeek,
      required this.todayTasks,
      required this.overdueCount});

  final Map<String, String> issues;
  final PremiumDashboardMetrics? premium;
  final Map<String, int> currentWeek, previousWeek;
  final List<Map<String, dynamic>> todayTasks;
  final int overdueCount;
}

class _HomePreviewState extends State<_HomePreview> {
  List<String?>? _rawKeys;
  DateTime? _cachedDay;
  _HomePreviewSnapshot? _cached;

  @override
  void didUpdateWidget(covariant _HomePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      _rawKeys = null;
      _cached = null;
      _cachedDay = null;
    }
  }

  _HomePreviewSnapshot _resolve() {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final raw = <String?>[
      widget.store.read(LearningGraph.key),
      widget.store.read(LessonProgress.key),
      widget.store.read(StudyPlan.key),
      widget.store.read(AssessmentEngine.historyKey),
    ];
    final previous = _rawKeys;
    if (_cached != null &&
        _cachedDay == day &&
        previous != null &&
        previous.length == raw.length) {
      var unchanged = true;
      for (var index = 0; index < raw.length; index++) {
        if (!identical(raw[index], previous[index]) &&
            raw[index] != previous[index]) {
          unchanged = false;
          break;
        }
      }
      if (unchanged) return _cached!;
    }
    final nodes = widget.store.readRecords(LearningGraph.key);
    final progress = widget.store.readRecords(LessonProgress.key);
    final tasks = widget.store.readRecords(StudyPlan.key);
    final assessments = widget.store.readRecords(AssessmentEngine.historyKey);
    final issues = HomeSourceHealth.problems(
        tasks: tasks,
        nodes: nodes,
        progress: progress,
        assessments: assessments);
    // A broken source can never be treated as verified zero progress.
    final result = _HomePreviewSnapshot(
      issues: issues,
      premium: issues.isEmpty
          ? PremiumDashboardMetrics.fromRecords(
              nodes: nodes,
              progress: progress,
              plan: tasks,
              assessments: assessments,
              now: now)
          : null,
      currentWeek: issues.isEmpty
          ? HomeMetricsTrends.window(
              tasks: tasks, assessments: assessments, now: now, days: 7)
          : const {},
      previousWeek: issues.isEmpty
          ? HomeMetricsTrends.window(
              tasks: tasks,
              assessments: assessments,
              now: now,
              days: 7,
              previous: true)
          : const {},
      todayTasks: issues.isEmpty
          ? DashboardFocus.dueToday(tasks, now: now, limit: 4)
          : const [],
      overdueCount: issues.isEmpty
          ? DashboardFocus.overdue(tasks, now: now, limit: tasks.length).length
          : 0,
    );
    _rawKeys = raw;
    _cachedDay = day;
    return _cached = result;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: widget.store.revision,
      builder: (context, _) {
        try {
          final snapshot = _resolve();
          if (snapshot.issues.isNotEmpty) {
            return HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('المؤشرات بحاجة إلى مراجعة مصادرها'),
                          const SizedBox(height: 8),
                          for (final item in snapshot.issues.values)
                            Text('• $item'),
                          const SizedBox(height: 6),
                          const Text(
                              'لن نعرض أصفارًا مضللة عند تعذر التحقق من البيانات.')
                        ])));
          }
          return HorizonPanel(
              padding: EdgeInsets.zero,
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DashboardVisualScope(
                            store: widget.store,
                            scope: 'learner',
                            title: 'تخصيص مخططات لوحة الطالب',
                            builder: (context, options) => options.showCharts
                                ? RepaintBoundary(
                                    child: PremiumLearningAnalytics(
                                        data: snapshot.premium!))
                                : const HorizonNotice(
                                    icon: Icons.visibility_off_outlined,
                                    title: 'المخططات مخفية حسب اختيارك',
                                    body:
                                        'لم تتغير سجلات دراستك أو المهام المحفوظة.')),
                        const SizedBox(height: 20),
                        ReferenceSplitLayout(
                            breakpoint: 1000,
                            primary: _TodayTasksPreview(
                                store: widget.store,
                                appearance: widget.appearance,
                                tasks: snapshot.todayTasks,
                                overdueCount: snapshot.overdueCount),
                            secondary: RepaintBoundary(
                                child: HorizonPanel(
                                    child: _WeeklyEvidenceChart(
                                        current: snapshot.currentWeek,
                                        previous: snapshot.previousWeek)))),
                        const SizedBox(height: 16),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          FilledButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeModuleScreen(
                                          store: widget.store,
                                          appearance: widget.appearance,
                                          moduleId: 'section_01_item_04',
                                          title: 'خطة اليوم'))),
                              icon: const Icon(Icons.today_rounded),
                              label: const Text('إدارة خطة اليوم')),
                          OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeCoachScreen(
                                          store: widget.store))),
                              icon: const Icon(Icons.auto_awesome_outlined),
                              label: const Text('ماذا أدرس الآن؟')),
                          OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeFocusScreen(
                                          store: widget.store))),
                              icon: const Icon(Icons.timer_outlined),
                              label: const Text('جلسة تركيز')),
                          IconButton(
                              tooltip: 'مصمم الرئيسية',
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => HomeLayoutEditorScreen(
                                          store: widget.store))),
                              icon: const Icon(Icons.tune_outlined)),
                        ]),
                      ])));
        } catch (_) {
          // Do not cache a failed decode; a later repair can be retried.
          _cached = null;
          _rawKeys = null;
          return const HorizonNotice(
              icon: Icons.report_problem_outlined,
              title: 'تعذر تحميل مؤشرات الرئيسية',
              body:
                  'لم تُحذف أي بيانات. افتح لوحة الطالب أو راجع النسخة الاحتياطية.',
              isError: true);
        }
      });
}

/// Today's plan uses the persisted study plan, never a demo fixture.
/// The button opens the existing task manager; this preview cannot mutate tasks.
class _TodayTasksPreview extends StatelessWidget {
  const _TodayTasksPreview(
      {required this.store,
      required this.appearance,
      required this.tasks,
      required this.overdueCount});
  final LocalStore store;
  final Appearance appearance;
  final List<Map<String, dynamic>> tasks;
  final int overdueCount;

  void _openTasks(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HomeModuleScreen(
            store: store,
            appearance: appearance,
            moduleId: 'section_01_item_04',
            title: 'خطة اليوم')));
  }

  @override
  Widget build(BuildContext context) => HomeTodayTimeline(
      tasks: tasks, overdue: overdueCount, onManage: () => _openTasks(context));
}

/// No synthetic data: the bars count completed tasks with real completion
/// timestamps in the two last seven-calendar-day windows.
class _WeeklyEvidenceChart extends StatelessWidget {
  const _WeeklyEvidenceChart({required this.current, required this.previous});
  final Map<String, int> current;
  final Map<String, int> previous;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = current['completed'] ?? 0;
    final b = previous['completed'] ?? 0;
    final peak = a > b ? a : b;
    Widget row(String title, int count, Color color) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          SizedBox(
              width: 124, child: Text(title, style: theme.textTheme.bodySmall)),
          Expanded(
              child: ClipRRect(
                  borderRadius: AcademyDesignMetrics.scaled(context, 9),
                  child: LinearProgressIndicator(
                      value: peak == 0 ? 0 : count / peak,
                      minHeight: 9,
                      color: color,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest))),
          const SizedBox(width: 12),
          SizedBox(
              width: 30,
              child: Text('$count',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w800))),
        ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('إنجاز المهام خلال أسبوعين',
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w800)),
      row('الأسبوع الحالي', a, theme.colorScheme.primary),
      row('الأسبوع السابق', b, theme.colorScheme.tertiary),
      const SizedBox(height: 5),
      Text(
          peak == 0
              ? 'لا توجد أحداث إكمال مؤرخة في هاتين الفترتين.'
              : 'مقارنة أحداث إكمال المهام المؤرخة؛ ليست مقياسًا لإتقان المهارات.',
          style: theme.textTheme.bodySmall),
    ]);
  }
}

const _homeDescriptions = <String, String>{
  'section_01_item_01': 'لوحة قيادة، مؤشرات، هدف يومي، وجلسات مقبلة',
  'section_01_item_02': 'نسب الإنجاز والاتجاه الأسبوعي والتذكر الذاتي',
  'section_01_item_03': 'ابدأ الدروس واستكملها وتابع المسارات',
  'section_01_item_04': 'أنشئ مهام اليوم، أنجزها وعدل مواعيدها',
  'section_01_item_05': 'العمل المتأخر وترتيب أولوياته وإعادة جدولته',
  'section_01_item_06': 'سجل زمني حقيقي للتقدم والمهام والتقييمات',
  'section_01_item_07': 'توصيات محلية مبنية على بياناتك الفعلية',
  'section_01_item_08': 'اختصارات قابلة للتعديل وإعادة الترتيب',
};
