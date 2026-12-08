import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../core/home/student_dashboard_operations.dart';
import 'widgets/student_dashboard_operations_panel.dart';
import 'home_goals_screen.dart';
import 'home_journey_screen.dart';
import '../calendar/academic_calendar_screen.dart';
import '../../core/home/student_dashboard_recommendations.dart';
import 'widgets/student_dashboard_recommendations_panel.dart';
import '../../core/home/student_dashboard_integrity.dart';
import '../../core/home/home_journey.dart';
import 'widgets/student_dashboard_integrity_panel.dart';
import 'widgets/student_dashboard_task_queue.dart';
import '../../core/home/student_dashboard_brief.dart';
import 'widgets/student_dashboard_command.dart';
import '../../core/learning/study_duration.dart';
import '../../app/widgets/academy_card.dart';
import 'widgets/dashboard_settings_studio.dart';
import 'widgets/premium_task_dialog.dart';
import 'widgets/student_customization_studio.dart';
import '../../app/widgets/timed_tooltip.dart';
import 'widgets/student_dashboard_premium.dart';
import 'widgets/student_journey_panel.dart';
import 'widgets/student_period_insights.dart';
import 'widgets/student_recent_activity.dart';
import 'widgets/student_examples_preview.dart';
import '../../app/brand/academy_brand.dart';
import '../../core/home/student_visual_settings.dart';
import '../../core/home/learner_motivation.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_select_field.dart';
import 'package:flutter/services.dart';
import '../../core/storage/local_store.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/learning/home_overview.dart';
import '../../core/learning/dashboard_activity.dart';
import '../../core/learning/dashboard_focus.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/home/home_hub.dart';
import '../../core/home/premium_dashboard_metrics.dart';
import '../../core/learning/recent_activity.dart';
import '../../core/learning/assessment_insights.dart';
import '../../core/learning/study_planner.dart';
import '../../core/learning/today_agenda.dart';
import '../../core/learning/day_plan_budget.dart';
import '../../core/learning/day_timeline.dart';
import '../../core/home/home_focus.dart';
import '../../core/calendar/academic_calendar.dart';
import 'home_focus_screen.dart';
import '../../core/home/dashboard_shortcuts.dart';
import '../../core/home/dashboard_settings.dart';
import '../../core/home/dashboard_layout.dart';
import '../../core/home/home_goals.dart';
import '../../core/learning/agenda_status.dart';
import '../../core/learning/day_plan_filters.dart';
import '../../core/learning/recurring_sessions.dart';
import '../../core/notifications/local_reminders.dart';
import '../../core/notifications/notification_preferences.dart';
import 'performance_indicators_screen.dart';
import 'progress_tracking_screen.dart';
import '../learning/learning_graph_screen.dart';
import '../workspace/assessment_insights_screen.dart';
import '../workspace/study_workspace.dart';

import '../../core/errors/academy_error_text.dart';

class LearnerDashboardScreen extends StatefulWidget {
  const LearnerDashboardScreen({super.key, required this.store, this.onSearch});
  final LocalStore store;

  /// Opens the global search of the host screen. Null when the host has none; the search action is then hidden.
  final VoidCallback? onSearch;
  @override
  State<LearnerDashboardScreen> createState() => _LearnerDashboardScreenState();
}

class _LearnerDashboardScreenState extends State<LearnerDashboardScreen> {
  late Map<String, int> summary;
  late List<Map<String, dynamic>> upcoming;
  late List<int> weekCounts;
  List<Map<String, String>> inProgress = [];
  List<Map<String, dynamic>> agenda = [];
  String agendaPriority = 'all';
  String agendaStatus = 'all';
  String subjectFilter = 'all';
  String kindFilter = 'all';
  String sourceFilter = 'all';
  int planDay = 0;
  List<Map<String, dynamic>> _goalRecords = const [];
  Map<String, int> _integrityMetrics = const {};
  List<Map<String, dynamic>> _journeyRecords = const [];
  List<Map<String, dynamic>> _sessionRecords = const [];
  String recentFilter = 'all';
  DashboardSettings settings =
      const DashboardSettings(name: '', mode: 'normal');
  List<String> shortcutOrder = DashboardShortcuts.defaults;
  List<Map<String, dynamic>> layout = DashboardLayout.defaults();
  Map<String, Map<String, String>> shortcutStyles = {};
  Set<String> shortcutHidden = {};
  late List<Map<String, dynamic>> dueToday;
  late List<Map<String, dynamic>> overdueTasks;
  late int streak;
  List<Map<String, dynamic>> _plan = const [];
  List<Map<String, dynamic>> _nodes = const [];
  List<Map<String, dynamic>> _progress = const [];
  List<Map<String, dynamic>> _assessments = const [];
  String? _planRaw;
  String? _sessionsRaw;
  List<Map<String, dynamic>> focusHistory = [];
  List<Map<String, dynamic>> calendarEvents = [];
  bool _busy = false;
  late List<Map<String, String>> recommended;
  String? error;

  /// Non-blocking notice when stored plan rows fail validation. The rows are shown as stored and never rewritten here.
  String? planWarning;
  bool _initialDataLoaded = false;
  bool _refreshScheduled = false;
  bool _dashboardRefreshing = false;
  DateTime? _lastDashboardRefresh;

  StudentVisualSettings visual = const StudentVisualSettings();
  bool _visualEditing = false;
  StudentVisualSettings? _visualSnapshot;
  List<Map<String, dynamic>>? _layoutSnapshot;
  List<Map<String, String>> allRecent = [];

  void _startVisualEditing() {
    setState(() {
      _visualSnapshot = visual;
      _layoutSnapshot = [
        for (final row in layout) {...row}
      ];
      _visualEditing = true;
    });
  }

  Future<void> _saveVisualEditing() async {
    final previousLayout = widget.store.read(DashboardLayout.key);
    try {
      await widget.store
          .write(DashboardLayout.key, DashboardLayout.encode(layout));
      try {
        await widget.store.write(StudentVisualSettings.key, visual.encode());
      } catch (error) {
        // A second Hive write can fail; attempt to restore the first key.
        if (previousLayout == null) {
          await widget.store.remove(DashboardLayout.key);
        } else {
          await widget.store.write(DashboardLayout.key, previousLayout);
        }
        rethrow;
      }
      if (!mounted) return;
      setState(() {
        _visualEditing = false;
        _visualSnapshot = null;
        _layoutSnapshot = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ تخصيص لوحة الطالب')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر حفظ التخصيص: ${describeError(error)}')));
    }
  }

  void _cancelVisualEditing() => setState(() {
        visual = _visualSnapshot ?? const StudentVisualSettings();
        if (_layoutSnapshot != null) {
          layout = [
            for (final row in _layoutSnapshot!) {...row}
          ];
        }
        _visualSnapshot = null;
        _layoutSnapshot = null;
        _visualEditing = false;
      });

  void _resetVisualPreview() => setState(() {
        visual = const StudentVisualSettings();
        layout = DashboardLayout.defaults();
      });

  Future<void> _reloadDashboardForStudio() async {
    if (!mounted || _dashboardRefreshing) return;
    setState(() => _dashboardRefreshing = true);
    try {
      // `refresh` reads all dashboard sources from the persisted LocalStore.
      // This does not download server updates; it is a local-data refresh.
      setState(refresh);
      if (error != null) throw StateError(error!);
      if (!mounted) return;
      setState(() => _lastDashboardRefresh = DateTime.now());
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث سجلات لوحة الطالب المحلية')));
    } finally {
      if (mounted) setState(() => _dashboardRefreshing = false);
    }
  }

  Future<void> _refreshDashboardButton() async {
    try {
      await _reloadDashboardForStudio();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر تحديث لوحة الطالب: ${describeError(error)}')));
      }
    }
  }

  Future<void> _openCustomizationStudio() async {
    final result = await Navigator.of(context).push<StudentCustomizationResult>(
        MaterialPageRoute(
            builder: (_) => StudentCustomizationStudio(
                initialLayout: layout,
                initialVisual: visual,
                onRefresh: _reloadDashboardForStudio)));
    if (result == null || !mounted) return;
    final originalLayout = widget.store.read(DashboardLayout.key);
    final originalVisual = widget.store.read(StudentVisualSettings.key);
    try {
      await widget.store
          .write(DashboardLayout.key, DashboardLayout.encode(result.layout));
      try {
        await widget.store
            .write(StudentVisualSettings.key, result.visual.encode());
      } catch (_) {
        if (originalLayout == null) {
          await widget.store.remove(DashboardLayout.key);
        } else {
          await widget.store.write(DashboardLayout.key, originalLayout);
        }
        rethrow;
      }
      if (!mounted) return;
      setState(() {
        layout = DashboardLayout.normalize(result.layout);
        visual = result.visual;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ تصميم لوحة الطالب وتطبيقه')));
    } catch (error) {
      if (!mounted) return;
      // Saving both settings uses separate local keys: undo a successful first
      // write if the second write failed, without replacing live data.
      try {
        if (originalVisual == null) {
          await widget.store.remove(StudentVisualSettings.key);
        } else {
          await widget.store.write(StudentVisualSettings.key, originalVisual);
        }
      } catch (_) {/* The next load will still use valid saved preferences. */}
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر حفظ تخصيص اللوحة: ${describeError(error)}')));
    }
  }

  Widget _personalizationControls() {
    final theme = Theme.of(context);
    return AcademyCard(
        child: Padding(
            padding: const EdgeInsets.all(10),
            child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!_visualEditing)
                    FilledButton.tonalIcon(
                        onPressed: _openCustomizationStudio,
                        icon: const Icon(Icons.dashboard_customize_outlined),
                        label: const Text('تخصيص اللوحة'))
                  else ...[
                    FilledButton.icon(
                        onPressed: _saveVisualEditing,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('حفظ التخصيص')),
                    OutlinedButton.icon(
                        onPressed: _cancelVisualEditing,
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('إلغاء التخصيص')),
                    TextButton.icon(
                        onPressed: _resetVisualPreview,
                        icon: const Icon(Icons.restart_alt_rounded),
                        label: const Text('استعادة الافتراضي')),
                    SizedBox(
                        width: 192,
                        child: AcademySelectField<String>(
                          label: 'كثافة العرض',
                          icon: Icons.view_compact_outlined,
                          value: visual.density,
                          options: const {
                            'comfortable': 'عرض مريح',
                            'balanced': 'عرض متوازن',
                            'compact': 'عرض مكثف'
                          },
                          onChanged: (value) {
                            if (value != null) {
                              setState(() =>
                                  visual = visual.copyWith(density: value));
                            }
                          },
                        )),
                    SizedBox(
                        width: 192,
                        child: AcademySelectField<String>(
                          label: 'لون اللوحة',
                          icon: Icons.palette_outlined,
                          value: visual.accent,
                          options: const {
                            'ocean': 'أزرق سماوي',
                            'emerald': 'زمردي',
                            'violet': 'بنفسجي'
                          },
                          onChanged: (value) {
                            if (value != null) {
                              setState(() =>
                                  visual = visual.copyWith(accent: value));
                            }
                          },
                        )),
                    SizedBox(
                        width: 192,
                        child: AcademySelectField<int>(
                          label: 'آخر الأنشطة',
                          icon: Icons.history_outlined,
                          value: visual.activityLimit,
                          options: const {
                            3: 'آخر 3 أنشطة',
                            5: 'آخر 5 أنشطة',
                            10: 'آخر 10 أنشطة',
                            20: 'آخر 20 نشاطًا',
                            30: 'آخر 30 نشاطًا'
                          },
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => visual =
                                  visual.copyWith(activityLimit: value));
                            }
                          },
                        )),
                    FilterChip(
                        label: const Text('اتجاهات التعلم'),
                        selected: visual.showTrends,
                        onSelected: (v) => setState(
                            () => visual = visual.copyWith(showTrends: v))),
                    FilterChip(
                        label: const Text('وصول سريع'),
                        selected: visual.showQuickAccess,
                        onSelected: (v) => setState(() =>
                            visual = visual.copyWith(showQuickAccess: v))),
                  ],
                  OutlinedButton.icon(
                      onPressed: _startVisualEditing,
                      icon: const Icon(Icons.tune_rounded),
                      label: const Text('تعديل سريع')),
                  if (_visualEditing)
                    OutlinedButton.icon(
                        onPressed: _editLayout,
                        icon: const Icon(Icons.grid_view_rounded),
                        label: const Text('ترتيب الأقسام')),
                  if (_visualEditing)
                    Text('معاينة غير محفوظة',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: theme.colorScheme.error)),
                ])));
  }

  @override
  void initState() {
    super.initState();
    // Do not decode every local data collection on the route's first frame.
    // Showing a real loading state is better than a blank frame while Web
    // performs its first dashboard aggregation on the UI isolate.
    widget.store.revision.addListener(_onRevision);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        refresh();
        _initialDataLoaded = true;
      });
    });
  }

  void _onRevision() {
    // The store revision is global. Coalesce changes into the next frame
    // instead of re-decoding the whole dashboard once per local write.
    // Unlike a raw Timer this schedules a frame and remains deterministic
    // under Flutter widget tests and immediate navigation.
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (mounted && _initialDataLoaded) setState(refresh);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    widget.store.revision.removeListener(_onRevision);
    super.dispose();
  }

  void refresh() {
    try {
      final plan = widget.store.readRecords(StudyPlan.key);
      final nodes = widget.store.readRecords(LearningGraph.key);
      final progress = widget.store.readRecords(LessonProgress.key);
      final assessments = widget.store.readRecords(AssessmentEngine.historyKey);
      _plan = plan;
      final planIssues = StudyPlan.validate(plan);
      planWarning = planIssues.isEmpty
          ? null
          : 'سجل الخطة يحتوي على بيانات غير صالحة: ${planIssues.first}';
      if (!_visualEditing) {
        layout = DashboardLayout.decode(widget.store.read(DashboardLayout.key));
        visual = StudentVisualSettings.decode(
            widget.store.read(StudentVisualSettings.key));
      }
      settings = DashboardSettings.fromRecords(
          widget.store.readRecords(DashboardSettings.key));
      _goalRecords = _readGoals();
      _planRaw = widget.store.read(StudyPlan.key);
      _nodes = nodes;
      _progress = progress;
      _assessments = assessments;
      summary = HomeOverview.summary(
        nodes: nodes,
        progress: progress,
        plan: plan,
        assessments: assessments,
      );
      streak = DashboardActivity.streakDays(plan);
      recommended = HomeHub.recommendations(
          tasks: plan,
          nodes: nodes,
          progress: progress,
          weakSubjects: AssessmentInsights.bySubject(assessments),
          now: DateTime.now(),
          limit: 3,
          weakBelow: settings.weakThreshold);
      allRecent = RecentActivity.build(
          plan: plan,
          progress: progress,
          nodes: nodes,
          assessments: assessments,
          limit: 100000);
      upcoming = DashboardActivity.upcoming(plan);
      weekCounts = DashboardActivity.completionsThisWeek(plan);
      inProgress =
          RecentActivity.inProgressLessons(progress: progress, nodes: nodes);
      _sessionsRaw = widget.store.read(StudyPlanner.sessionsKey);
      _sessionRecords = widget.store.readRecords(StudyPlanner.sessionsKey);
      try {
        _journeyRecords = widget.store.readRecords(HomeJourney.key);
      } catch (_) {
        _journeyRecords = const [];
      }
      agenda = TodayAgenda.build(
          widget.store.readRecords(StudyPlanner.sessionsKey), DateTime.now());
      final shortcutRecords = widget.store.readRecords(DashboardShortcuts.key);
      shortcutOrder = DashboardShortcuts.order(shortcutRecords);
      shortcutStyles = DashboardShortcuts.styles(shortcutRecords);
      shortcutHidden = DashboardShortcuts.hiddenIds(shortcutRecords);
      dueToday = DashboardFocus.dueToday(plan);
      overdueTasks = DashboardFocus.overdue(plan);
      focusHistory = widget.store.readRecords(HomeFocus.historyKey);
      calendarEvents = widget.store.readRecords(AcademicCalendar.key);
      // This panel is optional: corrupt secondary sources must not take down
      // the entire student dashboard or silently rewrite legacy records.
      try {
        _integrityMetrics = StudentDashboardIntegrity.summarize(
            goals: widget.store.readRecords(HomeGoals.key),
            journeys: _journeyRecords,
            sessions: _sessionRecords,
            focus: focusHistory,
            tasks: plan,
            now: DateTime.now());
      } catch (_) {
        _integrityMetrics = const {};
      }
      error = null;
    } catch (e) {
      error = 'تعذر قراءة بيانات لوحة المتابعة: ${describeError(e)}';
      planWarning = null;
      summary = {};
      allRecent = [];
      upcoming = [];
      weekCounts = List<int>.filled(7, 0);
      inProgress = [];
      agenda = [];
      shortcutOrder = DashboardShortcuts.defaults;
      shortcutStyles = {};
      shortcutHidden = {};
      settings = const DashboardSettings(name: '', mode: 'normal');
      _goalRecords = const [];
      dueToday = [];
      overdueTasks = [];
      focusHistory = [];
      calendarEvents = [];
      _integrityMetrics = const {};
      streak = 0;
      recommended = [];
      _plan = const [];
      _planRaw = null;
      _nodes = const [];
      _progress = const [];
      _assessments = const [];
    }
  }

  Future<void> _complete(Map<String, dynamic> task) async {
    final title = task['title']?.toString() ?? 'مهمة دراسية';
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('تأكيد الإنجاز'),
              content: Text(
                  'سيُسجَّل وقت الإنجاز الآن للمهمة: "$title". هل تريد المتابعة؟'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('تأكيد')),
              ],
            ));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final next = HomeHub.completeTask(
          _plan, task['id'].toString(), true, DateTime.now());
      // Compare-and-set: refuses to overwrite if the stored plan changed since this screen read it.
      await widget.store.writeRecordsBatch({StudyPlan.key: next},
          expectedRaw: {StudyPlan.key: _planRaw});
      messenger.showSnackBar(const SnackBar(content: Text('تم تسجيل الإنجاز')));
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('تعذر حفظ الإنجاز: ${describeError(e)}')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Moves an unfinished task to a new date chosen by the learner, after confirmation.
  /// Uses the same compare-and-set save as completion.
  Future<void> _reschedule(Map<String, dynamic> task) async {
    final title = task['title']?.toString() ?? 'مهمة دراسية';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await horizonShowDatePicker(
        context: context,
        initialDate: today.add(const Duration(days: 1)),
        firstDate: today,
        lastDate: today.add(const Duration(days: 365)),
        helpText: 'اختر موعداً جديداً');
    if (picked == null || !mounted) return;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('تأكيد التأجيل'),
              content: Text(
                  'سيُنقل موعد "$title" إلى ${HomeHub.day(picked)}. هل تريد المتابعة؟'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('تأكيد')),
              ],
            ));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final next = HomeHub.rescheduleTask(_plan, task['id'].toString(), picked);
      await widget.store.writeRecordsBatch({StudyPlan.key: next},
          expectedRaw: {StudyPlan.key: _planRaw});
      messenger.showSnackBar(const SnackBar(content: Text('تم تأجيل الموعد')));
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('تعذر حفظ التأجيل: ${describeError(e)}')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Overdue tasks first, then tasks due today. Both use the same predicates
  /// as the stat sheets, with no artificial display limit.
  List<Widget> _urgentRows() {
    Widget row(Map<String, dynamic> task, IconData icon, String subtitle) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: HorizonListRow(
              leading: Icon(icon),
              title: Text(task['title']?.toString() ?? 'مهمة دراسية',
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(subtitle),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    tooltip: 'تأجيل الموعد',
                    icon: const Icon(Icons.event_repeat_outlined),
                    onPressed: _busy ? null : () => _reschedule(task)),
                IconButton(
                    tooltip: 'تسجيل الإنجاز',
                    icon: const Icon(Icons.check_circle_outline),
                    onPressed: _busy ? null : () => _complete(task)),
              ])),
        );
    return [
      ...DashboardFocus.overdue(_plan, limit: 100000).map((t) => row(
          t,
          Icons.event_busy_outlined,
          'متأخرة • الموعد: ${t['date'] ?? 'غير محدد'}')),
      ...DashboardFocus.dueToday(_plan, limit: 100000)
          .map((t) => row(t, Icons.today_outlined, 'مستحقة اليوم')),
    ];
  }

  Future<void> _openFullActivity() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => StudentActivityLogScreen(events: allRecent)));
  }

  Future<void> _editSettings() async {
    final result = await Navigator.of(context).push<DashboardSettings>(
        MaterialPageRoute(
            builder: (_) => DashboardSettingsStudio(initial: settings)));
    if (result == null || !mounted) return;
    try {
      await widget.store
          .writeRecords(DashboardSettings.key, result.toRecords());
      if (!mounted) return;
      setState(() {
        settings = result;
        refresh();
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('حُفظت إعدادات الطالب وطُبّقت على لوحة المتابعة')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('تعذر حفظ إعدادات لوحة الطالب: ${describeError(e)}')));
      }
    }
  }

  /// Active goals, or none while the learner keeps goals hidden or the goal records are invalid.
  List<Map<String, dynamic>> _readGoals() {
    if (!settings.showGoals) return const [];
    final raw = widget.store.readRecords(HomeGoals.key);
    if (HomeGoals.validate(raw).isNotEmpty) return const [];
    return raw.where((g) => g['archived'] != true).toList();
  }

  /// Goal cards measured from recorded events. A goal that cannot be measured is skipped, not shown with a guess.
  List<Widget> _goalBlock() {
    if (!settings.showGoals || _goalRecords.isEmpty) return const [];
    final now = DateTime.now();
    final rows = <Widget>[];
    for (final goal in _goalRecords) {
      try {
        final m = HomeGoals.measure(goal,
            tasks: _plan,
            progress: _progress,
            focus: focusHistory,
            assessments: _assessments,
            now: now);
        rows.add(Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HorizonListRow(
              leading: Icon(m['complete'] == true
                  ? Icons.emoji_events_outlined
                  : Icons.flag_outlined),
              title: Text(goal['title']?.toString() ?? 'هدف'),
              subtitle: Text(
                  '${HomeGoals.metrics[goal['metric']] ?? ''}: ${m['current']} من ${m['target']}'
                  '${m['atRisk'] == true ? ' • الوتيرة الحالية لا تكفي' : ''}'),
            )));
      } on FormatException {
        continue;
      }
    }
    if (rows.isEmpty) return const [];
    return [
      const HorizonSectionHeader(
          title: 'أهدافي',
          icon: Icons.flag_outlined,
          subtitle: 'تُقاس من الأحداث المسجلة فقط'),
      ...rows,
      const SizedBox(height: 8),
    ];
  }

  Future<void> open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(refresh);
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialDataLoaded) {
      return Scaffold(
        appBar: AcademyAppBar(title: const Text('لوحة متابعة الطالب')),
        body: const Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('جارٍ تحميل لوحة الطالب من السجلات المحلية...'),
        ])),
      );
    }
    try {
      return _buildDashboard(context);
    } catch (error, trace) {
      debugPrint('Learner dashboard layout failed: $error\n$trace');
      return Scaffold(
        appBar: AcademyAppBar(title: const Text('لوحة متابعة الطالب')),
        body: Center(
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.warning_amber_rounded, size: 44),
                  const SizedBox(height: 12),
                  const Text(
                      'تعذر تجهيز عرض لوحة الطالب، ولم تُغيَّر بياناتك.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => setState(refresh),
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ]))),
      );
    }
  }

  Color _studentAccent() => switch (visual.accent) {
        'emerald' => const Color(0xFF079A89),
        'violet' => const Color(0xFF7655D6),
        _ => const Color(0xFF0879C9),
      };

  Widget _buildDashboard(BuildContext context) {
    final done = (summary['lessonsDone'] ?? 0) + (summary['tasksDone'] ?? 0);
    final total = (summary['lessons'] ?? 0) + (summary['tasks'] ?? 0);
    final urgent = _urgentRows();
    final blocks = _sectionBlocks(urgent: urgent);
    // Ctrl+N adds a task on desktop and web keyboards; it does nothing on touch-only devices.
    return MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations:
                visual.performanceMode || visual.motionLevel == 'off'),
        child: TooltipTheme(
            data: TooltipThemeData(
              waitDuration: const Duration(milliseconds: 350),
              showDuration: Duration(seconds: visual.tooltipSeconds),
              exitDuration: const Duration(milliseconds: 100),
            ),
            child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.keyN, control: true):
                      _addTask
                },
                child: Focus(
                    autofocus: true,
                    child: Scaffold(
                      appBar: AcademyAppBar(
                        title: Row(mainAxisSize: MainAxisSize.min, children: [
                          const AcademyBrandMark(size: 34),
                          const SizedBox(width: 9),
                          const Flexible(
                              child: Text('لوحة متابعة الطالب',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)),
                          if (MediaQuery.sizeOf(context).width > 1250) ...[
                            const SizedBox(width: 16),
                            Text('أكاديمية الآفاق الذكية',
                                style: Theme.of(context).textTheme.labelLarge),
                          ],
                        ]),
                        bottom: const HorizonAppBarAccent(),
                        actions: [
                          TimedTooltip(
                              message: 'استوديو تخصيص لوحة الطالب',
                              visibleFor:
                                  Duration(seconds: visual.tooltipSeconds),
                              child: IconButton(
                                  icon: const Icon(
                                      Icons.dashboard_customize_rounded),
                                  onPressed: _openCustomizationStudio)),
                          TimedTooltip(
                              message: 'إعدادات الدراسة والوقت',
                              visibleFor:
                                  Duration(seconds: visual.tooltipSeconds),
                              child: IconButton(
                                  icon: const Icon(Icons.tune_rounded),
                                  onPressed: _editSettings)),
                          TimedTooltip(
                              message: 'تحديث بيانات لوحة الطالب',
                              visibleFor:
                                  Duration(seconds: visual.tooltipSeconds),
                              child: IconButton(
                                  icon: _dashboardRefreshing
                                      ? const SizedBox(
                                          width: 17,
                                          height: 17,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : const Icon(Icons.refresh),
                                  onPressed: _dashboardRefreshing
                                      ? null
                                      : _refreshDashboardButton)),
                        ],
                      ),
                      body: error != null
                          ? Center(
                              child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Text(error!)))
                          : _framed(
                              LayoutBuilder(builder: (context, constraints) {
                              final panels = <Widget>[
                                if (planWarning != null)
                                  AcademyCard(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .errorContainer,
                                      child: Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: Text(planWarning!,
                                              style: TextStyle(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onErrorContainer)))),
                                _personalizationControls(),
                                if (_lastDashboardRefresh != null)
                                  Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                          start: 12, bottom: 5),
                                      child: Text(
                                          'آخر تحديث محلي: ${_lastDashboardRefresh!.hour.toString().padLeft(2, '0')}:${_lastDashboardRefresh!.minute.toString().padLeft(2, '0')}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall)),
                                StudentDashboardHero(
                                    title: settings.mode == 'exam'
                                        ? 'استعد لاختباراتك بثقة 📚'
                                        : settings.mode == 'morning'
                                            ? 'صباح النشاط والإنجاز ☀️'
                                            : (settings.name.isEmpty
                                                ? 'مرحبًا بك في رحلة تعلمك 👋'
                                                : 'مرحبًا مجددًا، ${settings.name} 👋'),
                                    message: LearnerMotivation.message(
                                        done: done,
                                        total: total,
                                        weekly: DashboardFocus.weeklyTotal(
                                            weekCounts),
                                        overdue: overdueTasks.length),
                                    done: done,
                                    total: total,
                                    onStart: _addTask,
                                    highlight: _studentAccent()),
                                StudentDashboardCommand(
                                  brief: StudentDashboardBrief.calculate(_plan,
                                      now: DateTime.now()),
                                  onNewTask: _addTask,
                                  onUrgent: () => _showSources(
                                      'المهام المتأخرة',
                                      _overdueRule,
                                      _overdueRows()),
                                  onPlan: () => _runShortcut('graph'),
                                  onRefresh: _refreshDashboardButton,
                                  refreshing: _dashboardRefreshing,
                                ),
                                StudentDashboardOperationsPanel(
                                  metrics: StudentDashboardOperations.summarize(
                                      goals: _goalRecords,
                                      journeys: _journeyRecords,
                                      sessions: _sessionRecords,
                                      focus: focusHistory,
                                      now: DateTime.now()),
                                  onGoals: () => open(
                                      HomeGoalsScreen(store: widget.store)),
                                  onJourneys: () => open(
                                      HomeJourneyScreen(store: widget.store)),
                                  onCalendar: () => open(AcademicCalendarScreen(
                                      store: widget.store)),
                                  onFocus: () => open(
                                      HomeFocusScreen(store: widget.store)),
                                  onRefresh: _refreshDashboardButton,
                                ),
                                StudentDashboardIntegrityPanel(
                                  metrics: _integrityMetrics,
                                  onFocus: () => _runShortcut('focus'),
                                  onRefresh: _refreshDashboardButton,
                                ),
                                StudentDashboardRecommendationsPanel(
                                  suggestions:
                                      StudentDashboardRecommendations.build(
                                          tasks: _plan,
                                          goals: _goalRecords,
                                          journeys: _journeyRecords,
                                          sessions: _sessionRecords,
                                          progress: _progress,
                                          assessments: _assessments,
                                          integrity: _integrityMetrics,
                                          now: DateTime.now()),
                                  onAction: (action) {
                                    switch (action) {
                                      case 'urgent':
                                        _showSources('المهام المتأخرة',
                                            _overdueRule, _overdueRows());
                                        break;
                                      case 'tasks':
                                      case 'plan':
                                        _runShortcut('graph');
                                        break;
                                      case 'focus':
                                        _runShortcut('focus');
                                        break;
                                      case 'assessments':
                                        _runShortcut('insights');
                                        break;
                                      case 'progress':
                                        _runShortcut('progress');
                                        break;
                                      case 'new_task':
                                        _addTask();
                                        break;
                                      default:
                                        _refreshDashboardButton();
                                    }
                                  },
                                ),
                                StudentDashboardTaskQueue(
                                  tasks: _plan,
                                  onNewTask: _addTask,
                                  onOpenPlan: () => _runShortcut('graph'),
                                  onComplete: _complete,
                                  onReschedule: _reschedule,
                                  busy: _busy ||
                                      planWarning != null ||
                                      error != null,
                                ),
                                ..._sectionWidgets(blocks,
                                    wide: constraints.maxWidth >= 900 &&
                                        MediaQuery.textScalerOf(context)
                                                .scale(1) <
                                            1.4),
                                ...blocks['footer']!,
                              ];
                              return HorizonListView.builder(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 14, 16, 28),
                                  itemCount: panels.length,
                                  itemBuilder: (context, index) => Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 11),
                                      child: panels[index]));
                            })),
                    )))));
  }

  /// One list of widgets per main section. Order, visibility and width come from [layout].
  Map<String, List<Widget>> _sectionBlocks({required List<Widget> urgent}) {
    return {
      'summary': [
        const HorizonSectionHeader(
            title: 'ملخص دراستك',
            icon: Icons.dashboard_outlined,
            subtitle: 'بطاقات موحّدة قابلة للضغط، مستمدة من بياناتك المحفوظة'),
        StudentMetricStrip(
            density: visual.density,
            accent: visual.accent,
            metrics: [
              StudentMetric(
                  'عناصر مكتملة',
                  '${summary['lessonsDone'] ?? 0} / ${summary['lessons'] ?? 0}',
                  Icons.school_outlined,
                  Colors.deepPurple,
                  description: 'الدروس المكتملة المحفوظة في تقدمك',
                  onTap: () => _showSources(
                      'العناصر المكتملة', _lessonRule, _completedLessonRows())),
              StudentMetric(
                  'مهام منجزة',
                  '${summary['tasksDone'] ?? 0} / ${summary['tasks'] ?? 0}',
                  Icons.task_alt_rounded,
                  Colors.teal,
                  description: 'المهام المنجزة من خطة الدراسة',
                  onTap: () => _showSources(
                      'المهام المنجزة', _taskRule, _doneTaskRows())),
              StudentMetric('مهام متأخرة', '${summary['overdue'] ?? 0}',
                  Icons.event_busy_outlined, Colors.deepOrange,
                  onTap: () => _showSources(
                      'المهام المتأخرة', _overdueRule, _overdueRows())),
              StudentMetric('تقييمات مسجلة', '${summary['assessments'] ?? 0}',
                  Icons.quiz_outlined, Colors.blue,
                  onTap: () => _showSources(
                      'التقييمات المسجلة', _assessmentRule, _assessmentRows())),
              StudentMetric('سلسلة الدراسة', '$streak يوم',
                  Icons.local_fire_department_outlined, Colors.orange,
                  description:
                      'أيام متتالية لها إنجاز مسجل، وليست أيامًا مخططة',
                  onTap: () => _showSources(
                      'سلسلة الدراسة', _streakRule, _doneTaskRows())),
            ]),
      ],
      'next': [
        const HorizonSectionHeader(
            title: 'الخطوة التالية',
            icon: Icons.lightbulb_outline,
            subtitle: 'مقترحات من بياناتك المحلية، ولكل مقترح سبب ظاهر'),
        if (recommended.isEmpty)
          const HorizonEmptyState(
              icon: Icons.check_circle_outline,
              title: 'لا توجد توصيات الآن',
              body:
                  'ستظهر المقترحات مع أسبابها عند وجود مهام أو عناصر تحتاج متابعة.'),
        ...recommended.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HorizonListRow(
                leading: Icon(_recIcon(item['type'])),
                title: Text(item['title'] ?? 'عنصر'),
                subtitle: Text(item['reason'] ?? '')))),
      ],
      'progress': [
        StudentJourneyPanel(
            metrics: PremiumDashboardMetrics.fromRecords(
                nodes: _nodes,
                progress: _progress,
                plan: _plan,
                assessments: _assessments),
            showTrends: visual.showTrends,
            accent: _studentAccent(),
            onLessons: () => _showSources(
                'الدروس المكتملة', _lessonRule, _completedLessonRows()),
            onTasks: () =>
                _showSources('المهام المنجزة', _taskRule, _doneTaskRows()),
            onAssessments: () => _showSources(
                'التقييمات المسجلة', _assessmentRule, _assessmentRows())),
      ],
      'week': [
        StudentPeriodInsights(
            events: allRecent,
            store: widget.store,
            accent: _studentAccent(),
            initialChart: settings.chartType),
      ],
      'resume': [
        const HorizonSectionHeader(
            title: 'أكمل من حيث توقفت',
            icon: Icons.play_circle_outline,
            subtitle: 'دروس قيد الدراسة، مرتبة بآخر تحديث مسجل'),
        if (inProgress.isEmpty)
          const HorizonEmptyState(
              icon: Icons.menu_book_outlined,
              title: 'لا توجد دروس قيد الدراسة',
              body: 'تظهر هنا الدروس التي بدأتها ولم تكملها.')
        else
          ...inProgress.map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: HorizonListRow(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(item['title'] ?? 'عنصر دراسي'),
                  subtitle: Text('آخر تحديث: ${_stamp(item['updatedAt'])}')))),
      ],
      'urgent': [
        const HorizonSectionHeader(
            title: 'المهام العاجلة',
            icon: Icons.priority_high_rounded,
            subtitle: 'المتأخرة أولاً، ثم مستحقات اليوم'),
        if (urgent.isEmpty)
          const HorizonEmptyState(
              icon: Icons.verified_outlined,
              title: 'لا توجد مهام عاجلة',
              body: 'لا مهام متأخرة ولا مستحقة اليوم.'),
        ...urgent,
      ],
      'plan': [
        const HorizonSectionHeader(
            title: 'خطة اليوم',
            icon: Icons.today_outlined,
            subtitle: 'جلسات مخطط الدراسة لليوم، مرتبة بوقتها'),
        if (agenda.isEmpty)
          const HorizonEmptyState(
              icon: Icons.event_available_outlined,
              title: 'لا جلسات مسجلة لليوم',
              body: 'أضف جلسة من مخطط الدراسة لتظهر هنا مرتبة بوقتها.')
        else
          ..._dayPlanBlock(),
      ],
      'upcoming': [
        const HorizonSectionHeader(
            title: 'المهام القادمة', icon: Icons.event_note_outlined),
        if (upcoming.isEmpty)
          const HorizonEmptyState(
              icon: Icons.event_available_outlined,
              title: 'لا توجد مهام قادمة غير مكتملة',
              body: 'أضف مهمة من الخطة الدراسية لتظهر هنا.'),
        ...upcoming.map((task) => _taskTile(task, Icons.event_note_outlined)),
      ],
      'shortcuts': [
        if (visual.showQuickAccess)
          StudentQuickAccess(
              visual: visual,
              onCustomize: _editShortcuts,
              actions: [
                for (final id in shortcutOrder)
                  if (!shortcutHidden.contains(id) &&
                      (id != 'search' || widget.onSearch != null))
                    (
                      title: _shortcutLabel(id),
                      icon: _shortcutIcon(id),
                      onTap: () => _runShortcut(id),
                      tooltip:
                          'افتح ${_shortcutLabel(id)} — للوصول إلى خدمة تعليمية مرتبطة بسجلاتك'
                    ),
              ]),
      ],
      'goals': _goalBlock(),
      'recent': [
        StudentRecentActivity(
            events: allRecent,
            kind: recentFilter,
            onKind: (value) => setState(() => recentFilter = value),
            onViewAll: _openFullActivity,
            limit: visual.activityLimit),
      ],
      'footer': [
        const StudentExamplesPreview(),
        const SizedBox(height: 10),
        const HorizonNotice(
            icon: Icons.info_outline,
            title: 'كيف تُحسب النتائج؟',
            body:
                'النتائج تعتمد على سجلات التطبيق المحلية. وقت الإنجاز هو وقت تسجيل الحالة، وليس قياساً لمدة الدراسة.'),
      ],
    };
  }

  /// Turns the visible sections into widgets in layout order. On wide screens,
  /// two consecutive half-width sections sit side by side; everything else is full width.
  List<Widget> _sectionWidgets(Map<String, List<Widget>> blocks,
      {required bool wide}) {
    final out = <Widget>[];
    final pair = <String>[];
    void flush() {
      if (pair.isEmpty) return;
      if (pair.length == 1) {
        out.addAll(blocks[pair.first] ?? const []);
      } else {
        out.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: blocks[pair[0]] ?? const [])),
          const SizedBox(width: 16),
          Expanded(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: blocks[pair[1]] ?? const [])),
        ]));
      }
      pair.clear();
    }

    // The supplied screenshot: a main analytics canvas on the right and a
    // narrow quick-access/activity lane on the left (RTL). Only fresh/default
    // layouts use this preset; previously saved custom order is preserved.
    final visible = DashboardLayout.visibleOnly(layout);
    final orderedIds = [for (final row in visible) row['id'] as String];
    final defaultIds = [
      for (final row in DashboardLayout.defaults()) row['id'] as String
    ];
    final isDefaultLayout = orderedIds.length == defaultIds.length &&
        List.generate(defaultIds.length, (i) => orderedIds[i] == defaultIds[i])
            .every((v) => v) &&
        visible.every((row) => row['width'] == 'full');
    if (!wide && isDefaultLayout) {
      for (final id in const [
        'summary',
        'shortcuts',
        'progress',
        'week',
        'recent',
        'next',
        'resume',
        'urgent',
        'plan',
        'upcoming',
        'goals'
      ]) {
        out.addAll(blocks[id] ?? const <Widget>[]);
      }
      return out;
    }
    if (wide && isDefaultLayout) {
      out.addAll(blocks['summary'] ?? const <Widget>[]);
      out.add(const SizedBox(height: 12));
      out.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            flex: 3,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...(blocks['progress'] ?? const <Widget>[]),
                  const SizedBox(height: 12),
                  ...(blocks['week'] ?? const <Widget>[])
                ])),
        const SizedBox(width: 14),
        SizedBox(
            width: 300,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...(blocks['shortcuts'] ?? const <Widget>[]),
                  const SizedBox(height: 12),
                  ...(blocks['recent'] ?? const <Widget>[])
                ])),
      ]));
      for (final section in visible) {
        final id = section['id'] as String;
        if (!{'summary', 'progress', 'week', 'shortcuts', 'recent'}
            .contains(id)) {
          out.addAll(blocks[id] ?? const []);
        }
      }
      return out;
    }
    for (final section in DashboardLayout.visibleOnly(layout)) {
      final id = section['id'] as String;
      if (wide && section['width'] == 'half') {
        pair.add(id);
        if (pair.length == 2) flush();
      } else {
        flush();
        out.addAll(blocks[id] ?? const []);
      }
    }
    flush();
    return out;
  }

  /// Lets the learner reorder, hide and widen sections. Nothing changes until Save.
  Future<void> _editLayout() async {
    var draft = [
      for (final s in layout) {...s}
    ];
    final save = await horizonShowBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, setD) => SafeArea(
                  child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('تخصيص لوحة الطالب',
                          style: Theme.of(ctx).textTheme.titleLarge),
                      const SizedBox(height: 4),
                      const Text(
                          'رتّب الأقسام، وأخفِ ما لا تحتاجه، واعرض بعضها بنصف الصفحة على الشاشات العريضة.'),
                      const SizedBox(height: 10),
                      Flexible(
                          child: HorizonListView
                              .children(shrinkWrap: true, children: [
                        for (var i = 0; i < draft.length; i++) ...[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(DashboardLayout.labelOf(
                                draft[i]['id'] as String)),
                            subtitle: Text(
                                draft[i]['visible'] == true ? 'ظاهر' : 'مخفي'),
                            trailing:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(
                                  tooltip: 'أعلى',
                                  icon: const Icon(Icons.keyboard_arrow_up),
                                  onPressed: i == 0
                                      ? null
                                      : () => setD(() => draft =
                                          DashboardLayout.move(draft,
                                              draft[i]['id'] as String, -1))),
                              IconButton(
                                  tooltip: 'أسفل',
                                  icon: const Icon(Icons.keyboard_arrow_down),
                                  onPressed: i == draft.length - 1
                                      ? null
                                      : () => setD(() => draft =
                                          DashboardLayout.move(draft,
                                              draft[i]['id'] as String, 1))),
                              Switch(
                                  value: draft[i]['visible'] == true,
                                  onChanged: (v) => setD(() => draft =
                                      DashboardLayout.setVisible(
                                          draft, draft[i]['id'] as String, v))),
                            ]),
                          ),
                          if (DashboardLayout.halfAllowed
                              .contains(draft[i]['id']))
                            SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                    'عرض نصف الصفحة على الشاشات العريضة'),
                                value: draft[i]['width'] == 'half',
                                onChanged: (v) => setD(() => draft =
                                    DashboardLayout.setWidth(
                                        draft,
                                        draft[i]['id'] as String,
                                        v ? 'half' : 'full'))),
                        ],
                      ])),
                      const SizedBox(height: 8),
                      // Wraps on narrow phones instead of overflowing.
                      HorizonFlow(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            TextButton(
                                onPressed: () => setD(
                                    () => draft = DashboardLayout.defaults()),
                                child: const Text('استعادة الترتيب الأصلي')),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('حفظ التخصيص')),
                          ]),
                    ]),
              ))),
    );
    if (save != true) return;
    if (_visualEditing) {
      // The unified Save/Cancel toolbar owns persistence during preview.
      if (mounted) setState(() => layout = DashboardLayout.normalize(draft));
      return;
    }
    try {
      await widget.store
          .write(DashboardLayout.key, DashboardLayout.encode(draft));
      if (mounted) setState(() => layout = DashboardLayout.normalize(draft));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر حفظ ترتيب الأقسام: ${describeError(error)}')));
      }
    }
  }

  Widget _framed(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth: settings.phonePreview ? 390 : double.infinity),
          child: child));

  static const _priorityLabels = {
    'all': 'الكل',
    'high': 'عالية',
    'normal': 'عادية',
    'low': 'منخفضة'
  };
  static const _statusLabels = {
    'all': 'كل الحالات',
    'upcoming': 'قادمة',
    'now': 'حان وقتها',
    'late': 'فاتت'
  };

  /// Budget summary, notices, priority filter and the sessions of today's agenda.
  List<Widget> _dayPlanBlock() {
    final dayAgenda = TodayAgenda.build(
        widget.store.readRecords(StudyPlanner.sessionsKey), DateTime.now(),
        dayOffset: planDay);
    final budget = DayPlanBudget.evaluate(
        agenda: dayAgenda,
        taskCount: planDay == 0 ? dueToday.length : dayAgenda.length,
        budgetMinutes: settings.dayBudgetMinutes,
        maxTasks: settings.maxTasksPerDay,
        focusMinutes: settings.focusMinutes,
        breakMinutes: settings.breakMinutes,
        budgetSeconds: settings.exactDayBudgetSeconds,
        focusSeconds: settings.exactFocusSeconds,
        breakSeconds: settings.exactBreakSeconds);
    final exams = _examsOn(DateTime.now());
    final ordered =
        exams.isEmpty ? dayAgenda : DayTimeline.prioritizeForExam(dayAgenda);
    final now = DateTime.now();
    final byPriority = agendaPriority == 'all'
        ? ordered
        : ordered
            .where((s) =>
                (s['priority']?.toString() ?? 'normal') == agendaPriority)
            .toList();
    final bySubject = subjectFilter == 'all'
        ? byPriority
        : byPriority.where((s) => _subjectOf(s) == subjectFilter).toList();
    final byKind = kindFilter == 'all'
        ? bySubject
        : bySubject
            .where((s) => DayPlanFilters.activityKind(s, _plan) == kindFilter)
            .toList();
    final bySource = sourceFilter == 'all'
        ? byKind
        : byKind
            .where((s) => DayPlanFilters.matchesSource(s, sourceFilter))
            .toList();
    final shown = agendaStatus == 'all'
        ? bySource
        : bySource
            .where((s) => AgendaStatus.at(s, now) == agendaStatus)
            .toList();
    final over = budget['overBudgetMinutes'] as int;
    final outside = [
      for (final s in dayAgenda)
        if (_outsideStudyHours(s)) s
    ];
    return [
      if (outside.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HorizonNotice(
                icon: Icons.schedule_outlined,
                title: 'جلسات خارج ساعات النشاط',
                body:
                    '${outside.length} جلسة تقع خارج ${settings.studyStartHour}:00 – ${settings.studyEndHour}:00. انقلها بالسحب أو عدّل الساعات من الإعدادات.')),
      if (exams.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HorizonNotice(
                icon: Icons.quiz_outlined,
                title: 'اليوم اختبار',
                body:
                    '${exams.map((e) => e['title']).join('، ')}. الجلسات عالية الأولوية تظهر أولاً.')),
      HorizonPanel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
            onTap: () => _showPlannedSources(dayAgenda),
            borderRadius: AcademyDesignMetrics.scaled(context, 8),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                    'المخطط: ${budget['plannedMinutes']} من ${budget['budgetMinutes']} دقيقة • اضغط لعرض مصدره'))),
        const SizedBox(height: 4),
        Text(
            'بومودورو: ${budget['focusBlocks']} جلسة تركيز بطول ${StudyDuration.label(settings.exactFocusSeconds)}، واستراحات ${StudyDuration.label(settings.exactBreakSeconds)}'),
        const SizedBox(height: 4),
        Text('مهام اليوم: ${budget['taskCount']} من سقف ${budget['maxTasks']}'),
      ])),
      if (over > 0)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: HorizonNotice(
                icon: Icons.schedule_rounded,
                title: 'الخطة تتجاوز الميزانية',
                body:
                    'بزيادة $over دقيقة. عدّل الميزانية من إعدادات اللوحة، أو انقل إحدى الجلسات.')),
      if (budget['overCap'] == true)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: HorizonNotice(
                icon: Icons.format_list_numbered_rounded,
                title: 'عدد مهام اليوم يتجاوز السقف',
                body:
                    'عدد المهام المستحقة ${budget['taskCount']} والسقف ${budget['maxTasks']}.')),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in const {0: 'اليوم', 1: 'غداً'}.entries)
          ChoiceChip(
              label: Text(e.value),
              selected: planDay == e.key,
              onSelected: (_) => setState(() => planDay = e.key)),
        for (final name in ['all', ..._subjectTitles()])
          ChoiceChip(
              label: Text(name == 'all' ? 'كل المواد' : name),
              selected: subjectFilter == name,
              onSelected: (_) => setState(() => subjectFilter = name)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in DayPlanFilters.kinds.entries)
          ChoiceChip(
              label: Text(e.value),
              selected: kindFilter == e.key,
              onSelected: (_) => setState(() => kindFilter = e.key)),
        for (final e in DayPlanFilters.sources.entries)
          ChoiceChip(
              label: Text(e.value),
              selected: sourceFilter == e.key,
              onSelected: (_) => setState(() => sourceFilter = e.key)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final entry in _priorityLabels.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: agendaPriority == entry.key,
              onSelected: (_) => setState(() => agendaPriority = entry.key)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final entry in _statusLabels.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: agendaStatus == entry.key,
              onSelected: (_) => setState(() => agendaStatus = entry.key)),
      ]),
      const SizedBox(height: 8),
      if (shown.isEmpty)
        const HorizonEmptyState(
            icon: Icons.filter_alt_off_outlined,
            title: 'لا جلسات تطابق الفلاتر اليوم')
      else
        ...shown.map((s) => _MovableSessionRow(
            onMove:
                settings.lockLayout ? null : (steps) => _moveSession(s, steps),
            child: _agendaRow(s))),
      ..._taskTimeRows(),
    ];
  }

  /// Adds one task to today's plan (or a chosen day). Additive only, so it needs no confirmation.
  /// The plan is saved with the same compare-and-set check as the other plan edits.
  /// The same validated task editor is used by Home and Student Dashboard.
  /// No task is written until the user confirms a complete draft.
  Future<void> _addTask() async {
    if (_busy || planWarning != null || error != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'لا يمكن إضافة مهمة قبل معالجة مشكلة بيانات خطة الدراسة.')));
      }
      return;
    }
    final draft = await showDialog<PremiumTaskDraft>(
      context: context,
      builder: (_) => PremiumTaskDialog(initialDate: DateTime.now()),
    );
    if (draft == null || !mounted) return;
    try {
      // Re-read the plan immediately before saving, so the saved revision and
      // the draft both come from the same snapshot. Never overwrite a task
      // created by another screen while this dialog was open.
      final previousRaw = widget.store.read(StudyPlan.key);
      final previous = widget.store.readRecords(StudyPlan.key);
      final errors = StudyPlan.validate(previous);
      if (errors.isNotEmpty) throw FormatException(errors.first);
      final next = HomeHub.createQuickTask(
        previous,
        draft.title,
        draft.date,
        draft.minutes,
        id: 'student_${DateTime.now().microsecondsSinceEpoch}',
      );
      next.last['durationSeconds'] = draft.durationSeconds;
      await widget.store.writeRecordsBatch({StudyPlan.key: next},
          expectedRaw: {StudyPlan.key: previousRaw});
      if (!mounted) return;
      setState(refresh);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تمت إضافة المهمة إلى خطتك الدراسية بنجاح')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'لم تُضف المهمة؛ لم تُغيَّر بياناتك: ${describeError(e)}')));
      }
    }
  }

  /// Exam events of the calendar on [day] (local), scheduled and not yet done.
  List<Map<String, dynamic>> _examsOn(DateTime day) {
    try {
      final from = DateTime(day.year, day.month, day.day);
      return AcademicCalendar.occurrences(
              calendarEvents, from, from.add(const Duration(days: 1)))
          .where((e) => e['type'] == 'exam' && e['status'] != 'done')
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Asks for confirmation, then moves the session by [steps] quarter-hours. Saved only on confirmation.
  Future<void> _moveSession(Map<String, dynamic> session, int steps) async {
    final messenger = ScaffoldMessenger.of(context);
    final raw = _sessionsRaw;
    try {
      final sessions = widget.store.readRecords(StudyPlanner.sessionsKey);
      final next =
          DayTimeline.moveSession(sessions, session, steps, DateTime.now());
      final movedIndex = [for (var i = 0; i < next.length; i++) i]
          .firstWhere((i) => next[i]['startsAt'] != sessions[i]['startsAt']);
      final moved = next[movedIndex];
      final movedId = moved['id']?.toString() ?? '';
      final start = StudyPlanner.parseTime(moved['startsAt'])!.toLocal();
      String two(int v) => v.toString().padLeft(2, '0');
      final clash = DayTimeline.overlaps(next, movedId);
      final exams = _examsOn(start);
      if (!mounted) return;
      final ok = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('تأكيد نقل الجلسة'),
                content: Text(
                    'الموعد الجديد: ${two(start.hour)}:${two(start.minute)}'
                    '${clash ? '\nتتداخل مع جلسة أخرى في اليوم نفسه.' : ''}'
                    '${exams.isEmpty ? '' : '\nاليوم اختبار في التقويم: ${exams.map((e) => e['title']).join('، ')}.'}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('تأكيد')),
                ],
              ));
      if (ok != true) return;
      await widget.store.writeRecordsBatch({StudyPlanner.sessionsKey: next},
          expectedRaw: {StudyPlanner.sessionsKey: raw});
      if (!mounted) return;
      setState(refresh);
      final reminderIssue = await _resyncReminders();
      if (reminderIssue != null && mounted) {
        messenger.showSnackBar(SnackBar(content: Text(reminderIssue)));
      }
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('لم تُنقل الجلسة: ${describeError(e)}')));
      if (mounted) setState(refresh);
    }
  }

  /// Planned minutes against focus-timer minutes for each of today's tasks. Tap to see the focus records.
  List<Widget> _taskTimeRows() {
    final rows = DayTimeline.taskTimes(_plan, focusHistory, DateTime.now());
    if (rows.isEmpty) return const [];
    return [
      const SizedBox(height: 12),
      const HorizonSectionHeader(
          title: 'وقت المهام: مخطط مقابل فعلي',
          icon: Icons.timer_outlined,
          subtitle: 'الفعلي من مؤقت التركيز المسجل لليوم. اضغط لعرض سجلاته.'),
      for (final row in rows)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HorizonListRow(
                leading: const Icon(Icons.timer_outlined),
                title: Text(row['title'] as String,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    'مخطط ${StudyDuration.label(((row['plannedSeconds'] ?? row['plannedMinutes'] * 60) as num).toInt())} • فعلي ${StudyDuration.label(((row['actualSeconds'] ?? row['actualMinutes'] * 60) as num).toInt())}'),
                onTap: () => _showFocusSources(row['title'] as String,
                    row['sources'] as List<Map<String, dynamic>>))),
    ];
  }

  void _showFocusSources(String title, List<Map<String, dynamic>> sources) {
    horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('سجلات التركيز: $title'),
              content: SizedBox(
                  width: double.maxFinite,
                  child: sources.isEmpty
                      ? const HorizonInlineEmpty(
                          'لا توجد جلسات تركيز مسجلة لهذه المهمة اليوم.')
                      : HorizonListView.children(shrinkWrap: true, children: [
                          for (final r in sources)
                            ListTile(
                                dense: true,
                                title: Text(
                                    StudyDuration.label(r['seconds'] as int)),
                                subtitle:
                                    Text(_stamp(r['endedAt']?.toString()))),
                        ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('إغلاق'))
              ],
            ));
  }

  Widget _agendaRow(Map<String, dynamic> session) {
    final start = StudyPlanner.parseTime(session['startsAt'])!.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final conflict = session['conflict'] == true;
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: HorizonListRow(
            leading: Icon(conflict
                ? Icons.warning_amber_rounded
                : Icons.schedule_outlined),
            title: Text(session['title']?.toString() ?? 'جلسة دراسية',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                '${two(start.hour)}:${two(start.minute)} • ${StudyDuration.label(StudyDuration.seconds(session, minutesKey: 'durationMinutes'))}'
                '${conflict ? ' • تتداخل مع جلسة أخرى اليوم' : ''}')));
  }

  Widget _openShortcut(String id) => switch (id) {
        'graph' => LearningGraphScreen(store: widget.store),
        'insights' => AssessmentInsightsScreen(store: widget.store),
        'performance' => PerformanceIndicatorsScreen(store: widget.store),
        'progress' => ProgressTrackingScreen(store: widget.store),
        _ => StudyWorkspace(store: widget.store),
      };

  IconData _shortcutIcon(String id) => switch (id) {
        'graph' => Icons.account_tree_outlined,
        'insights' => Icons.insights_outlined,
        'performance' => Icons.speed_outlined,
        'progress' => Icons.timeline_outlined,
        'search' => Icons.search_rounded,
        'focus' => Icons.timer_outlined,
        'add_task' => Icons.add_task_rounded,
        _ => Icons.menu_book_outlined,
      };

  List<String> _subjectTitles() => [
        for (final n in _nodes)
          if (n['level'] == 1 &&
              (n['title']?.toString() ?? '').trim().isNotEmpty)
            n['title'].toString(),
      ];

  /// Subject of a planned session, through its plan task and that task's learning node. Null when unknown.
  String? _subjectOf(Map<String, dynamic> session) {
    final planId = session['sourcePlanId']?.toString();
    if (planId == null) return null;
    final task = _plan.where((t) => t['id']?.toString() == planId).toList();
    if (task.isEmpty) return null;
    return RecentActivity.subjectFor(
        task.first['nodeId']?.toString() ?? '', _nodes);
  }

  /// True when a session starts before, or ends after, the chosen study hours.
  bool _outsideStudyHours(Map<String, dynamic> session) {
    final start = StudyPlanner.parseTime(session['startsAt'])?.toLocal();
    if (start == null) return false;
    final seconds =
        StudyDuration.seconds(session, minutesKey: 'durationMinutes');
    final end = start.add(Duration(seconds: seconds));
    final dayStart =
        DateTime(start.year, start.month, start.day, settings.studyStartHour);
    final dayEnd =
        DateTime(start.year, start.month, start.day, settings.studyEndHour);
    return start.isBefore(dayStart) || end.isAfter(dayEnd);
  }

  /// Lists the sessions behind the planned minutes shown in the budget panel.
  void _showPlannedSources(List<Map<String, dynamic>> sessions) {
    horizonShowBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SafeArea(
                child: HorizonListView.children(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                  const HorizonSectionHeader(
                      title: 'مصدر المخطط',
                      icon: Icons.source_outlined,
                      subtitle:
                          'الجلسات التي تُحسب في الدقائق المخططة لهذا اليوم'),
                  if (sessions.isEmpty)
                    const HorizonEmptyState(
                        icon: Icons.inbox_outlined,
                        title: 'لا جلسات في هذا اليوم'),
                  for (final s in sessions)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: HorizonListRow(
                            leading: const Icon(Icons.schedule_outlined),
                            title: Text(s['title']?.toString() ?? 'جلسة'),
                            subtitle: Text(
                                '${_clock(StudyPlanner.parseTime(s['startsAt'])?.toLocal())}${StudyDuration.label(StudyDuration.seconds(s, minutesKey: 'durationMinutes'))} • '
                                '${s['sourcePlanId'] == null ? 'جلسة مستقلة' : 'مرتبطة بمهمة'}'))),
                ])));
  }

  static String _clock(DateTime? at) => at == null
      ? ''
      : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')} • ';

  /// Re-schedules phone reminders with the planner's saved settings, so a moved session fires at its new time.
  /// Returns a message when the reminders could not be updated; the move itself is already saved.
  Future<String?> _resyncReminders() async {
    if (!LocalReminders.instance.supported) return null;
    try {
      final settings = widget.store.readRecords(StudyPlanner.settingsKey);
      final prefs = settings.isEmpty
          ? null
          : NotificationPreferences.normalize(settings.first);
      final enabled = settings.isEmpty || settings.first['enabled'] != false;
      final raw = settings.isEmpty ? null : settings.first['minutesBefore'];
      final minutes = raw is int && raw >= 0 && raw <= 480 ? raw : 15;
      final now = DateTime.now();
      final sessions = RecurringSessions.expand(
          widget.store.readRecords(StudyPlanner.sessionsKey),
          now.subtract(const Duration(hours: 2)),
          now.add(const Duration(days: 30)));
      await LocalReminders.instance.sync(sessions,
          enabled: enabled, minutesBefore: minutes, preferences: prefs);
      return null;
    } catch (e) {
      return 'تم نقل الجلسة، لكن تعذر تحديث تذكيرها: ${describeError(e)}';
    }
  }

  /// Runs a shortcut: opens its screen, or performs its action.
  void _runShortcut(String id) {
    if (id == 'focus') {
      open(HomeFocusScreen(store: widget.store));
    } else if (id == 'add_task') {
      _addTask();
    } else if (id == 'search') {
      // Leave the dashboard first so the search sheet opens over the host screen.
      if (widget.onSearch == null) return;
      Navigator.of(context).pop();
      widget.onSearch!();
    } else {
      open(_openShortcut(id));
    }
  }

  String _shortcutLabel(String id) {
    final custom = shortcutStyles[id]?['label'] ?? '';
    return custom.isNotEmpty ? custom : _defaultShortcutLabel(id);
  }

  static String _colorLabel(String name) => switch (name) {
        'red' => 'أحمر',
        'orange' => 'برتقالي',
        'green' => 'أخضر',
        'blue' => 'أزرق',
        'purple' => 'بنفسجي',
        _ => 'افتراضي',
      };

  String _defaultShortcutLabel(String id) => switch (id) {
        'graph' => 'الدروس والخطة',
        'insights' => 'تحليل التقييمات',
        'performance' => 'مؤشرات الأداء',
        'progress' => 'متابعة التقدم',
        'search' => 'بحث',
        'focus' => 'بدء جلسة تركيز',
        'add_task' => 'إضافة مهمة',
        _ => 'مركز العلوم',
      };

  Future<void> _editShortcuts() async {
    final messenger = ScaffoldMessenger.of(context);
    final initial = [
      for (final id in shortcutOrder)
        {
          'id': id,
          'label': shortcutStyles[id]?['label'] ?? '',
          'color': shortcutStyles[id]?['color'] ?? 'default'
        },
    ];
    final saved = await horizonShowBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        var rows = [for (final r in initial) Map<String, dynamic>.from(r)];
        var hidden = {...shortcutHidden};
        return StatefulBuilder(builder: (context, setSheet) {
          void moveRow(String id, int delta) => setSheet(() {
                final ids = [for (final r in rows) r['id'] as String];
                final next = DashboardShortcuts.move(ids, id, delta);
                rows = [
                  for (final nid in next) rows.firstWhere((r) => r['id'] == nid)
                ];
              });
          final available = [
            for (final id in DashboardShortcuts.allIds)
              if (!rows.any((r) => r['id'] == id) &&
                  (id != 'search' || widget.onSearch != null))
                id,
          ];
          return SafeArea(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const HorizonSectionHeader(
                            title: 'تخصيص الاختصارات',
                            icon: Icons.tune_rounded,
                            subtitle:
                                'رتّب كل اختصار، وغيّر اسمه ولونه، أو أخفِه. لا يُحفظ شيء قبل الضغط على حفظ.'),
                        ...List.generate(rows.length, (i) {
                          final id = rows[i]['id'] as String;
                          return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(children: [
                                      Icon(_shortcutIcon(id)),
                                      const SizedBox(width: 8),
                                      Expanded(
                                          child:
                                              Text(_defaultShortcutLabel(id))),
                                      IconButton(
                                          tooltip: 'لأعلى',
                                          icon: const Icon(Icons.arrow_upward),
                                          onPressed:
                                              i == 0 || settings.lockLayout
                                                  ? null
                                                  : () => moveRow(id, -1)),
                                      IconButton(
                                          tooltip: 'لأسفل',
                                          icon:
                                              const Icon(Icons.arrow_downward),
                                          onPressed: i == rows.length - 1 ||
                                                  settings.lockLayout
                                              ? null
                                              : () => moveRow(id, 1)),
                                      IconButton(
                                          tooltip: 'إخفاء',
                                          icon: const Icon(
                                              Icons.visibility_off_outlined),
                                          onPressed: () => setSheet(() {
                                                hidden.add(id);
                                                rows = [
                                                  for (final r in rows)
                                                    if (r['id'] != id) r
                                                ];
                                              })),
                                    ]),
                                    TextFormField(
                                      key: ValueKey('label_$id'),
                                      initialValue: rows[i]['label'] as String,
                                      maxLength:
                                          DashboardShortcuts.maxLabelLength,
                                      decoration: InputDecoration(
                                          labelText: 'الاسم المعروض (اختياري)',
                                          hintText: _defaultShortcutLabel(id)),
                                      onChanged: (v) => rows.firstWhere(
                                          (r) => r['id'] == id)['label'] = v,
                                    ),
                                    Wrap(spacing: 6, runSpacing: 6, children: [
                                      for (final c in DashboardShortcuts.colors)
                                        ChoiceChip(
                                            label: Text(_colorLabel(c)),
                                            selected: rows[i]['color'] == c,
                                            onSelected: (_) => setSheet(() =>
                                                rows.firstWhere((r) =>
                                                    r['id'] ==
                                                    id)['color'] = c)),
                                    ]),
                                  ]));
                        }),
                        if (available.isNotEmpty)
                          AcademySelectField<String>(
                            label: 'إضافة اختصار',
                            icon: Icons.add_circle_outline,
                            value: null,
                            options: {
                              for (final id in available)
                                id: _defaultShortcutLabel(id)
                            },
                            onChanged: (id) {
                              if (id == null) return;
                              setSheet(() {
                                hidden.remove(id);
                                rows = [
                                  ...rows,
                                  {'id': id, 'label': '', 'color': 'default'}
                                ];
                              });
                            },
                          ),
                        const SizedBox(height: 8),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                  onPressed: () =>
                                      Navigator.of(sheetContext).pop(),
                                  child: const Text('إلغاء')),
                              const SizedBox(width: 8),
                              FilledButton(
                                  onPressed: () => Navigator.of(sheetContext)
                                      .pop({'rows': rows, 'hidden': hidden}),
                                  child: const Text('حفظ')),
                            ]),
                      ])));
        });
      },
    );
    if (saved == null) return;
    try {
      final rows = (saved['rows'] as List).cast<Map<String, dynamic>>();
      final hidden = saved['hidden'] as Set<String>;
      await widget.store.writeRecords(DashboardShortcuts.key,
          DashboardShortcuts.encodeDetailed(rows, hidden));
      if (!mounted) return;
      setState(refresh);
      messenger
          .showSnackBar(const SnackBar(content: Text('تم حفظ الاختصارات')));
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('تعذر حفظ الاختصارات: ${describeError(e)}')));
    }
  }

  Widget _taskTile(Map<String, dynamic> task, IconData icon) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: HorizonListRow(
            leading: Icon(icon),
            title: Text(task['title']?.toString() ?? 'مهمة دراسية',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('الموعد: ${task['date'] ?? 'غير محدد'}'),
            trailing: Text('${task['minutes'] ?? 0} د')),
      );

  /// Shows the stored timestamp as "yyyy-mm-dd hh:mm" in local time.
  static String _stamp(String? iso) {
    final at = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (at == null) return 'وقت غير معروف';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
  }

  static IconData _recIcon(String? type) => switch (type) {
        'task' => Icons.task_alt_outlined,
        'lesson' => Icons.menu_book_outlined,
        'assessment' => Icons.quiz_outlined,
        _ => Icons.lightbulb_outline,
      };

  static const _lessonRule =
      'تُحسب العناصر التي حالتها "مكتملة" في سجل التقدم، وتُطابق معرّف عنصر موجود في مخطط التعلم.';
  static const _taskRule =
      'تُحسب المهام التي سُجّلت حالتها "منجزة" في خطة الدراسة. وقت الإنجاز هو وقت تسجيل الحالة.';
  static const _overdueRule =
      'تُحسب المهام غير المنجزة التي تاريخ استحقاقها قبل اليوم.';
  static const _assessmentRule =
      'تُحسب كل تقييم محفوظ في سجل التقييمات المحلي.';
  static const _streakRule =
      'السلسلة هي عدد الأيام المتتالية التي فيها مهمة منجزة مسجلة، وتبدأ من اليوم أو من أمس إن لم يكن لليوم إنجاز بعد.';

  static const _maxSourceRows = 60;

  List<Widget> _completedLessonRows() {
    final doneIds = _progress
        .where((e) => e['status'] == 2)
        .map((e) => e['id']?.toString())
        .toSet();
    final rows = _nodes
        .where((n) => doneIds.contains(n['id']?.toString()))
        .map((n) => HorizonListRow(
            leading: const Icon(Icons.school_outlined),
            title: Text(n['title']?.toString() ?? 'عنصر دراسي'),
            subtitle: const Text('مكتمل في سجل التقدم')))
        .toList();
    return rows.take(_maxSourceRows).toList();
  }

  List<Widget> _doneTaskRows() {
    final rows = _plan
        .where((e) => e['done'] == true)
        .map((e) => HorizonListRow(
            leading: const Icon(Icons.task_alt),
            title: Text(e['title']?.toString() ?? 'مهمة دراسية',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle:
                Text('وقت تسجيل الإنجاز: ${e['completedAt'] ?? 'غير مسجل'}')))
        .toList();
    return rows.take(_maxSourceRows).toList();
  }

  List<Widget> _overdueRows() {
    final rows = DashboardFocus.overdue(_plan, limit: 100000)
        .map((e) => HorizonListRow(
            leading: const Icon(Icons.event_busy_outlined),
            title: Text(e['title']?.toString() ?? 'مهمة دراسية',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('تاريخ الاستحقاق: ${e['date'] ?? 'غير محدد'}')))
        .toList();
    return rows.take(_maxSourceRows).toList();
  }

  List<Widget> _assessmentRows() {
    final rows = _assessments
        .map((e) => HorizonListRow(
            leading: const Icon(Icons.quiz_outlined),
            title: Text(
                e['title']?.toString() ?? e['subject']?.toString() ?? 'تقييم'),
            subtitle:
                Text('التاريخ: ${e['createdAt'] ?? e['date'] ?? 'غير مسجل'}')))
        .toList();
    return rows.take(_maxSourceRows).toList();
  }

  Future<void> _showSources(String title, String rule, List<Widget> rows) =>
      horizonShowBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (ctx) => DraggableScrollableSheet(
                expand: false,
                initialChildSize: .6,
                minChildSize: .4,
                maxChildSize: .9,
                builder: (ctx, controller) => HorizonListView.children(
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      HorizonSectionHeader(
                          title: title,
                          icon: Icons.source_outlined,
                          subtitle: 'عدد السجلات المعروضة: ${rows.length}'),
                      HorizonNotice(
                          icon: Icons.info_outline,
                          title: 'كيف يُحسب هذا الرقم؟',
                          body: rule),
                      if (rows.isEmpty)
                        const HorizonEmptyState(
                            icon: Icons.inbox_outlined,
                            title: 'لا توجد سجلات مصدر لهذا الرقم بعد'),
                      ...rows.map((r) => Padding(
                          padding: const EdgeInsets.only(bottom: 8), child: r)),
                    ]),
              ));
}

class _MovableSessionRow extends StatefulWidget {
  const _MovableSessionRow({this.onMove, required this.child});

  /// Null when the layout is locked: the row is shown without a working drag handle.
  final ValueChanged<int>? onMove;
  final Widget child;

  @override
  State<_MovableSessionRow> createState() => _MovableSessionRowState();
}

class _MovableSessionRowState extends State<_MovableSessionRow> {
  // One 15-minute step per 24 px of drag. Sensitivity is set by estimate; it needs a check on a phone.
  static const _pixelsPerStep = 24.0;
  static const _maxPreview = 96.0;
  double _dragged = 0;

  int get _steps => (_dragged / _pixelsPerStep).round();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final steps = _steps;
    return Row(children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: widget.onMove == null
            ? null
            : (d) => setState(() => _dragged += d.delta.dy),
        onVerticalDragEnd: (_) {
          final chosen = _steps;
          setState(() => _dragged = 0);
          // Dragging down moves the session later, like reading a timeline top to bottom.
          if (chosen != 0) widget.onMove?.call(chosen);
        },
        child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(Icons.drag_indicator_rounded,
                color: scheme.onSurfaceVariant)),
      ),
      Expanded(
          child: Transform.translate(
        offset: Offset(0, _dragged.clamp(-_maxPreview, _maxPreview).toDouble()),
        child: Stack(children: [
          widget.child,
          if (steps != 0)
            Positioned(
                left: 0,
                top: 0,
                child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: AcademyDesignMetrics.scaled(context, 8)),
                    child: Text(
                        '${steps > 0 ? '+' : ''}${steps * DayTimeline.stepMinutes} د',
                        style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700)))),
        ]),
      )),
    ]);
  }
}
