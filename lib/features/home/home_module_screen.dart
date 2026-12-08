import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import 'widgets/studio_remote_media_player.dart';
import 'widgets/studio_cloud_metric_tile.dart';
import 'dart:math' as math;
import '../../core/home/home_dynamic_cards.dart';
import 'widgets/studio_component_layout_view.dart';
import '../../core/home/studio_free_canvas.dart';
import '../../core/home/studio_card_media.dart';
import 'widgets/studio_free_canvas_board.dart';
import '../../core/home/home_card_visibility.dart';
import '../../core/home/home_card_palette.dart';
import '../../core/home/home_shortcut_order.dart';
import '../../core/home/home_shortcut_advanced.dart';
import '../../core/home/home_shortcut_profiles.dart';
import '../../core/home/home_shortcut_automation.dart';
import '../../core/home/recommendation_outcomes.dart';
import '../../core/knowledge/knowledge_pdf.dart';
import '../../core/home/recommendation_decision_log.dart';
import '../../core/home/recommendation_study_windows.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import '../../core/learning/day_plan_enterprise_report.dart';
import '../../core/learning/day_plan_focus_reconciliation.dart';
import '../../core/learning/day_plan_schedule.dart';
import '../../app/widgets/horizon_datetime_control.dart';
import 'widgets/today_task_query.dart';
import '../../core/learning/study_duration.dart';
import 'widgets/persistent_study_timer.dart' show PersistentStudyTimerDialog;
import '../../app/widgets/academy_card.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import 'widgets/premium_task_dialog.dart';
import 'widgets/day_plan_design.dart';
import 'widgets/academic_appointments_hub.dart';
import 'widgets/premium_today_summary.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' show Random;
import '../../app/appearance.dart';
import '../../app/performance_profile.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/home/dashboard_layout.dart';
import '../../core/home/home_hub.dart';
import '../../core/home/home_task_actions.dart';
import '../../core/home/home_device_identity.dart';
import '../../core/home/home_shortcut_context.dart';
import '../../core/home/home_shortcut_styles.dart';
import '../../core/home/home_recommendation_weights.dart';
import '../../app/widgets/horizon_charts.dart';
import '../academy/lesson_reading_screen.dart';
import '../../core/home/home_urgency.dart';
import '../../core/home/urgent_priority_engine.dart';
import '../../core/home/urgent_operations_insights.dart';
import '../../core/home/home_activity_view.dart';
import '../../core/home/home_activity_export.dart';
import '../../core/home/home_activity_insights.dart';
import '../../core/home/home_activity_chronology.dart';
import '../../core/home/home_activity_reference.dart';
import '../../core/notifications/local_reminders.dart';
import '../../core/learning/recent_activity.dart';
import '../../core/home/home_focus.dart';
import '../../core/home/home_intelligence.dart';
import '../../core/home/home_layout.dart';
import '../../core/home/home_layout_service.dart';
import '../../core/home/home_metric_evidence.dart';
import '../../core/home/home_schedule_insights.dart';
import 'widgets/metric_evidence_card.dart';
import '../../core/home/home_alerts.dart';
import 'home_focus_screen.dart';
import 'home_layout_editor_screen.dart';
import 'home_coach_screen.dart';
import 'home_alerts_screen.dart';
import 'home_goals_screen.dart';
import 'home_resume_screen.dart';
import 'home_journey_screen.dart';
import 'home_doctor_screen.dart';
import '../../core/home/home_goals.dart';
import '../../core/home/home_resume.dart';
import '../../core/home/home_journey.dart';
import '../../core/home/home_undo.dart';
import '../../core/home/home_decisions.dart';
import '../../core/home/home_plan_coordinator.dart';
import '../../core/home/home_recovery.dart';
import '../../core/home/home_motivation.dart';
import '../../core/home/home_event_log.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/assessment_insights.dart';
import '../../core/learning/dashboard_activity.dart';
import '../../core/learning/home_overview.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/home/home_progress_coordinator.dart';
import '../../core/learning/lesson_review_recommendations.dart';
import '../../core/learning/content_links.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/progress_tracking.dart';
import '../../core/home/home_recommendation_controls.dart';
import '../../core/home/home_recommendation_actions.dart';
import '../../core/home/home_recommendation_slots.dart';
import '../../core/learning/study_planner.dart';
import '../../core/storage/local_store.dart';
import '../../core/calendar/academic_calendar.dart';
import '../calendar/academic_calendar_screen.dart';
import '../knowledge/knowledge_studio_screen.dart';
import '../learning/learning_graph_screen.dart';
import '../workspace/assessment_insights_screen.dart';
import '../workspace/study_planner_screen.dart';
import '../workspace/study_workspace.dart';
import '../workspace/book_publishing_studio.dart';
import '../workspace/media_studio.dart';
import 'learner_dashboard_screen.dart';
import 'navigation/home_route_keys.dart';

import '../../core/errors/academy_error_text.dart';

/// Working modules for each of the eight built-in Home subsections.
/// Other catalog sections keep their existing routing until their own audit.
/// Intent for Ctrl+N on desktop and web: add a study task.
class _SearchIntent extends Intent {
  const _SearchIntent();
}

class _OpenLessonIntent extends Intent {
  const _OpenLessonIntent();
}

class _AddTaskIntent extends Intent {
  const _AddTaskIntent();
}

class HomeModuleScreen extends StatefulWidget {
  const HomeModuleScreen(
      {super.key,
      required this.store,
      required this.appearance,
      required this.moduleId,
      required this.title,
      this.onSearch,
      this.launchShortcut});
  final LocalStore store;
  final Appearance appearance;
  final String moduleId;
  final String title;

  /// Opens the global search of the academy home; null when the screen is opened without it.
  final VoidCallback? onSearch;

  /// Action requested from the phone launcher; run once after the first frame.
  final String? launchShortcut;
  @override
  State<HomeModuleScreen> createState() => _HomeModuleScreenState();
}

class _HomeModuleScreenState extends State<HomeModuleScreen> {
  List<Map<String, dynamic>> plan = [];
  List<Map<String, dynamic>> nodes = [];
  List<Map<String, dynamic>> progress = [];
  List<Map<String, dynamic>> history = [];
  List<Map<String, dynamic>> sessions = [];
  List<Map<String, dynamic>> focusHistory = [];
  List<Map<String, dynamic>> alertSnoozes = [];
  List<Map<String, dynamic>> contentLinks = [];
  List<Map<String, dynamic>> goals = [];
  List<Map<String, dynamic>> bookmarks = [];
  List<Map<String, dynamic>> journeys = [];
  List<Map<String, dynamic>> actionEvents = [];
  List<Map<String, dynamic>> academicEvents = [];
  String activitySearch = '';
  String activityFilter = 'all';
  String urgentStatus = 'all';
  String activityPeriod = 'all';
  DateTimeRange? activityCustomRange;
  String activitySubject = 'all';
  String activityTaskStatus = 'all';
  String recType = 'all';
  String recPriority = 'all';
  String recSubject = 'all';
  String urgentSubject = 'all';
  String urgentPeriod = 'all';
  String urgentKind = 'all';
  late Map<String, dynamic> preferences;
  final Set<String> unreadable = <String>{};
  bool saving = false;
  bool refreshQueued = false;
  bool refreshPending = false;
  String? settingsRaw;
  DateTime selectedDate = DateTime.now();
  String _todayStatus = 'all';
  String _todaySearch = '';
  final TextEditingController _todaySearchController = TextEditingController();
  String _todayPriority = 'all';
  String _todayOrder = 'priority';
  String _todayTimeScope = 'all';
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    preferences = HomeHub.normalizeSettings(null);
    // The learner board now has one canonical screen. Avoid preloading the
    // legacy board's 14 local collections before its own first frame.
    if (widget.moduleId != HomeRouteKeys.learnerBoard) {
      _load();
      widget.store.revision.addListener(_onLocalWrite);
    }
    final launch = widget.launchShortcut;
    if (launch != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openShortcut(launch);
      });
    }
  }

  @override
  void dispose() {
    _todaySearchController.dispose();
    widget.store.revision.removeListener(_onLocalWrite);
    super.dispose();
  }

  void _onLocalWrite() {
    if (!mounted) return;
    // A revision emitted during a save must not be dropped: the write may
    // have changed another source collection used by this dashboard.
    if (saving) {
      refreshPending = true;
      return;
    }
    if (refreshQueued) return;
    refreshQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      refreshQueued = false;
      if (!mounted) return;
      if (saving) {
        refreshPending = true;
      } else {
        setState(_load);
      }
    });
  }

  void _finishSaving() {
    if (!mounted) return;
    setState(() => saving = false);
    if (!refreshPending) return;
    refreshPending = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !saving) setState(_load);
    });
  }

  void _load() {
    unreadable.clear();
    List<Map<String, dynamic>> safe(String key) {
      try {
        return widget.store.readRecords(key);
      } catch (_) {
        unreadable.add(key);
        return [];
      }
    }

    plan = safe(StudyPlan.key);
    nodes = safe(LearningGraph.key);
    progress = safe(LessonProgress.key);
    history = safe(AssessmentEngine.historyKey);
    sessions = safe(StudyPlanner.sessionsKey);
    focusHistory = safe(HomeFocus.historyKey);
    alertSnoozes = safe(HomeAlerts.key);
    contentLinks = safe(ContentLinks.key);
    goals = safe(HomeGoals.key);
    bookmarks = safe(HomeResume.key);
    journeys = safe(HomeJourney.key);
    actionEvents = safe(HomeEventLog.key);
    academicEvents = safe(AcademicCalendar.key);
    settingsRaw = widget.store.read(HomeHub.settingsKey);
    final raw = safe(HomeHub.settingsKey);
    if (raw.length > 1 || raw.any((r) => r['id'] != 'home_preferences')) {
      unreadable.add(HomeHub.settingsKey);
    }
    preferences = HomeHub.normalizeSettings(raw.isEmpty ? null : raw.first);
    // Malformed sources stay untouched. Other systems remain available.
    if (StudyPlan.validate(plan).isNotEmpty) unreadable.add(StudyPlan.key);
    if (LearningGraph.validate(nodes).isNotEmpty) {
      unreadable.add(LearningGraph.key);
    }
    if (LessonProgress.validate(progress).isNotEmpty) {
      unreadable.add(LessonProgress.key);
    }
    if (HomeFocus.validateHistory(focusHistory).isNotEmpty) {
      unreadable.add(HomeFocus.historyKey);
    }
    if (HomeAlerts.validateSnoozes(alertSnoozes).isNotEmpty) {
      unreadable.add(HomeAlerts.key);
    }
    if (HomeGoals.validate(goals).isNotEmpty) unreadable.add(HomeGoals.key);
    if (HomeResume.validate(bookmarks).isNotEmpty) {
      unreadable.add(HomeResume.key);
    }
    if (HomeJourney.validate(journeys).isNotEmpty) {
      unreadable.add(HomeJourney.key);
    }
    if (HomeEventLog.validate(actionEvents).isNotEmpty) {
      unreadable.add(HomeEventLog.key);
    }
    if (AcademicCalendar.validate(academicEvents).isNotEmpty) {
      unreadable.add(AcademicCalendar.key);
      academicEvents = [];
    }
    if (sessions.any((row) => !StudyPlanner.validSession(row))) {
      unreadable.add(StudyPlanner.sessionsKey);
    }
  }

  DateTime? _lastRefresh;
  Future<void> _refresh() async {
    if (!mounted || saving || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      // Re-read every relevant collection, not just animate the refresh icon.
      // revision listeners remain responsible for writes from other screens.
      _load();
      if (!mounted) return;
      setState(() => _lastRefresh = DateTime.now());
      if (unreadable.isEmpty) {
        _message('اكتمل تحديث البيانات: ${plan.length} مهمة، '
            '${academicEvents.length} موعد أكاديمي، ${history.length} تقييم محفوظ');
      } else {
        _message(
            'اكتملت القراءة، لكن ${unreadable.length} مصادر تحتاج مراجعة؛ لم تحذف أي سجلات');
      }
    } catch (error) {
      _message('تعذر تحديث البيانات: ${describeError(error)}');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(_load);
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _writeSettings(Map<String, dynamic> next) async {
    if (saving || unreadable.contains(HomeHub.settingsKey)) {
      if (unreadable.contains(HomeHub.settingsKey)) {
        _message('تفضيلات الرئيسية غير قابلة للقراءة، ولن تُستبدل.');
      }
      return;
    }
    setState(() => saving = true);
    try {
      final valid = await HomeLayoutService(widget.store)
          .save(next, expectedRaw: settingsRaw);
      settingsRaw = widget.store.read(HomeHub.settingsKey);
      if (mounted) setState(() => preferences = valid);
    } catch (e) {
      _message('تعذر حفظ تفضيلات الرئيسية: ${describeError(e)}');
    } finally {
      _finishSaving();
    }
  }

  /// Checked optimistic edit; calendar and audit are committed together.
  /// This installation's identity. Created once on the first saved change, then reused.
  Future<Map<String, String>> _deviceIdentity() async {
    final stored = HomeDeviceIdentity.fromRecords(
        widget.store.readRecords(HomeDeviceIdentity.key));
    if (stored != null) return stored;
    final platform = kIsWeb
        ? 'web'
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => 'android',
            TargetPlatform.windows ||
            TargetPlatform.linux ||
            TargetPlatform.macOS =>
              'desktop',
            _ => 'other',
          };
    final created = HomeDeviceIdentity.create(Random.secure(), platform);
    await widget.store.writeRecords(HomeDeviceIdentity.key, [created]);
    return created;
  }

  /// Keeps the single overdue-tasks digest in step with the saved plan. Failures are reported, not hidden.
  Future<void> _syncDigest() async {
    try {
      final now = DateTime.now();
      final on = preferences['overdueDigest'] != false;
      await LocalReminders.instance.syncOverdueDigest(
          when: on
              ? HomeUrgency.digestTime(plan, now,
                  hour:
                      (preferences['overdueDigestHour'] as num?)?.toInt() ?? 18,
                  minute:
                      (preferences['overdueDigestMinute'] as num?)?.toInt() ??
                          0)
              : null,
          count: HomeUrgency.overdueCount(plan, now));
    } catch (e) {
      _message('تعذر تحديث تذكير المهام المتأخرة: ${describeError(e)}');
    }
  }

  Future<bool> _writePlan(List<Map<String, dynamic>> updated) async {
    if (saving ||
        unreadable.any((k) => [
              StudyPlan.key,
              StudyPlanner.sessionsKey,
              HomeEventLog.key
            ].contains(k))) {
      _message('الخطة أو التقويم أو سجل الإجراءات غير صالح؛ لم نعدل البيانات.');
      return false;
    }
    setState(() => saving = true);
    try {
      final device = await _deviceIdentity();
      final result = await HomePlanCoordinator.commit(
          store: widget.store,
          before: plan,
          after: updated,
          sessions: sessions,
          device: device);
      if (mounted) {
        setState(() {
          plan = updated;
          sessions = result.sessions;
          actionEvents = widget.store.readRecords(HomeEventLog.key);
        });
      }
      await _syncDigest();
      return true;
    } catch (e) {
      _message('تعذر حفظ تحديث مترابط: ${describeError(e)}');
      if (mounted) setState(_load);
      return false;
    } finally {
      _finishSaving();
    }
  }

  Future<void> _complete(Map<String, dynamic> task, bool done) async {
    final id = task['id']?.toString() ?? '';
    try {
      final before = plan.map((e) => Map<String, dynamic>.from(e)).toList();
      final after = HomeHub.completeTask(before, id, done, DateTime.now());
      if (!await _writePlan(after) || !mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 7),
          content: Text(done ? 'تم تسجيل إنجاز المهمة' : 'أُعيد فتح المهمة'),
          action: SnackBarAction(
              label: 'تراجع',
              onPressed: () async {
                try {
                  final restored = HomeUndo.restoreTask(
                      before: before, after: after, current: plan, id: id);
                  await _writePlan(restored);
                } catch (_) {
                  _message('لا يمكن التراجع بعد تغيير المهمة مرة أخرى.');
                }
              })));
    } catch (e) {
      _message('تعذر تحديث المهمة: ${describeError(e)}');
    }
  }

  Future<void> _exportDayReport() async {
    if (unreadable.contains(StudyPlan.key)) {
      _message('تعذر قراءة الخطة؛ لا يمكن تصدير تقرير غير موثوق.');
      return;
    }
    try {
      if (unreadable.contains(HomeFocus.historyKey)) {
        _message(
            'سجل التركيز غير قابل للقراءة؛ أصلح البيانات قبل تصدير التقرير الموحد.');
        return;
      }
      final report = DayPlanEnterpriseReport.csvWithFocus(
          plan, focusHistory, selectedDate);
      final day = '${selectedDate.year.toString().padLeft(4, '0')}-'
          '${selectedDate.month.toString().padLeft(2, '0')}-'
          '${selectedDate.day.toString().padLeft(2, '0')}';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ تقرير خطة اليوم',
        fileName: 'day_plan_$day.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: Uint8List.fromList(utf8.encode(report)),
      );
      if (mounted) {
        _message(path == null
            ? 'تم إلغاء حفظ التقرير'
            : 'تم طلب حفظ التقرير: $path');
      }
    } catch (error) {
      if (mounted) {
        _message('تعذر تصدير تقرير خطة اليوم: ${describeError(error)}');
      }
    }
  }

  Future<void> _reschedule(Map<String, dynamic> task) async {
    final original = HomeHub.validDate(task['date']) ?? DateTime.now();
    final date = await HorizonDateTimeControl.pick(context,
        initial: DayPlanSchedule.start(task) ?? original,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100));
    if (date == null || !mounted) return;
    try {
      final changed = HomeHub.rescheduleTask(plan, task['id'].toString(), date);
      final row = changed.firstWhere((r) => r['id'] == task['id']);
      row['startAt'] = DayPlanSchedule.encode(date);
      await _writePlan(changed);
    } catch (e) {
      _message('تعذرت إعادة الجدولة: ${describeError(e)}');
    }
  }

  /// Postpones an overdue task to a chosen day with a stated reason.
  Future<void> _postpone(Map<String, dynamic> task) async {
    const reasons = ['وقت غير كافٍ', 'تعارض مع موعد', 'أولوية أخرى'];
    final today = DateTime.now();
    DateTime chosenDate = DateTime(
        today.year,
        today.month,
        today.day + 1,
        DateTime.tryParse(task['startAt']?.toString() ?? '')?.hour ?? 9,
        DateTime.tryParse(task['startAt']?.toString() ?? '')?.minute ?? 0);
    var chosenReason = reasons.first;
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
              builder: (ctx, update) => AlertDialog(
                  title: const Text('تأجيل المهمة'),
                  content: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(task['title']?.toString() ?? 'مهمة'),
                        const SizedBox(height: 10),
                        ListTile(
                            leading: const Icon(Icons.schedule),
                            title: const Text('اختر التاريخ والساعة والدقيقة'),
                            subtitle:
                                Text(HorizonDateTimeControl.format(chosenDate)),
                            onTap: () async {
                              final picked = await HorizonDateTimeControl.pick(
                                  ctx,
                                  initial: chosenDate,
                                  firstDate: DateTime(
                                      today.year, today.month, today.day + 1),
                                  lastDate:
                                      DateTime(today.year + 5, 12, 31, 23, 59));
                              if (picked != null) {
                                update(() => chosenDate = picked);
                              }
                            }),
                        const SizedBox(height: 10),
                        const Text('سبب التأجيل'),
                        Wrap(spacing: 6, children: [
                          for (final r in reasons)
                            ChoiceChip(
                                label: Text(r),
                                selected: chosenReason == r,
                                onSelected: (_) =>
                                    update(() => chosenReason = r))
                        ]),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأجيل')),
                  ]),
            ));
    if (ok != true || !mounted) return;
    try {
      await _writePlan(HomeTaskActions.postpone(plan, task['id'].toString(),
          to: chosenDate, now: today, reason: chosenReason));
    } catch (e) {
      _message('تعذر تأجيل المهمة: ${describeError(e)}');
    }
  }

  /// Splits an overdue task into two blocks; the first keeps the original ID.
  Future<void> _split(Map<String, dynamic> task) async {
    final total = task['durationSeconds'] is int
        ? task['durationSeconds'] as int
        : (task['minutes'] as int? ?? 0) * 60;
    if (total < 2) {
      _message('المدة قصيرة جداً للتجزئة.');
      return;
    }
    final controller = TextEditingController(text: '${total ~/ 2}');
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: const Text('تجزئة المهمة بالثواني'),
                content: TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: controller,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        labelText: 'ثواني الجزء الأول (1 إلى ${total - 1})')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تجزئة')),
                ])));
    if (ok != true || !mounted) {
      controller.dispose();
      return;
    }
    final first = int.tryParse(controller.text.trim());
    controller.dispose();
    if (first == null || first < 1 || first >= total) {
      _message('أدخل مدة صحيحة بالثواني.');
      return;
    }
    try {
      final id = task['id'].toString();
      await _writePlan(HomeTaskActions.split(plan, id,
          newId: '$id:split:${DateTime.now().microsecondsSinceEpoch}',
          firstMinutes: (first + 59) ~/ 60,
          firstSeconds: first));
    } catch (e) {
      _message('تعذرت تجزئة المهمة: ${describeError(e)}');
    }
  }

  /// Use the premium editor but retain the existing validated coordinator:
  /// the editor does not write any records directly.
  Future<void> _addTask() async {
    if (saving || unreadable.contains(StudyPlan.key)) {
      _message('لا يمكن إضافة مهمة قبل تصحيح سجل خطة الدراسة.');
      return;
    }
    final draft = await showDialog<PremiumTaskDraft>(
        context: context,
        builder: (_) => PremiumTaskDialog(initialDate: selectedDate));
    if (draft == null || !mounted) return;
    try {
      final id = 'home_${DateTime.now().microsecondsSinceEpoch}';
      final created = HomeHub.createQuickTask(
          plan, draft.title, draft.date, draft.minutes,
          id: id);
      created.last['durationSeconds'] = draft.durationSeconds;
      created.last['priority'] = draft.priority;
      if (draft.startAt != null) {
        created.last['startAt'] = DayPlanSchedule.encode(draft.startAt!);
      }
      if (draft.notes.isNotEmpty) created.last['notes'] = draft.notes;
      if (await _writePlan(created) && mounted) {
        setState(() => selectedDate = draft.date);
        _message('تمت إضافة المهمة إلى خطة اليوم بنجاح');
      }
    } catch (error) {
      _message('تعذرت إضافة المهمة: ${describeError(error)}');
    }
  }

  Future<void> _editTask(Map<String, dynamic> task) async {
    if (saving || unreadable.contains(StudyPlan.key)) return;
    final date = StudyPlan.parseDateOnly(task['date']) ?? selectedDate;
    final draft = await showDialog<PremiumTaskDraft>(
        context: context,
        builder: (_) =>
            PremiumTaskDialog(initialDate: date, initialTask: task));
    if (draft == null || !mounted) return;
    try {
      final id = task['id'];
      final updated = plan.map((row) {
        if (row['id'] != id) return Map<String, dynamic>.from(row);
        return <String, dynamic>{
          ...row,
          'title': draft.title,
          'date':
              '${draft.date.year.toString().padLeft(4, '0')}-${draft.date.month.toString().padLeft(2, '0')}-${draft.date.day.toString().padLeft(2, '0')}',
          'minutes': draft.minutes,
          'durationSeconds': draft.durationSeconds,
          'priority': draft.priority,
          'notes': draft.notes,
          if (draft.startAt != null)
            'startAt': DayPlanSchedule.encode(draft.startAt!),
          if (draft.startAt == null) 'startAt': null
        }..removeWhere((k, v) => k == 'startAt' && v == null);
      }).toList();
      if (StudyPlan.validate(updated).isNotEmpty) {
        throw const FormatException('بيانات المهمة المعدلة غير صالحة');
      }
      if (await _writePlan(updated) && mounted) {
        setState(() => selectedDate = draft.date);
        _message('تم حفظ تعديلات المهمة');
      }
    } catch (e) {
      _message('تعذر تعديل المهمة: ${describeError(e)}');
    }
  }

  Future<void> _setProgress(Map<String, dynamic> node, int status) async {
    if (saving || unreadable.contains(LessonProgress.key)) {
      _message('سجلات تقدم الدروس غير صالحة، لم يُنفذ أي تعديل.');
      return;
    }
    final id = node['id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => saving = true);
    try {
      final next = await HomeProgressCoordinator.commit(
          store: widget.store,
          nodes: nodes,
          before: progress,
          nodeId: id,
          status: status);
      if (mounted) setState(() => progress = next);
    } catch (e) {
      _message('تعذر تحديث تقدم الدرس: ${describeError(e)}');
    } finally {
      _finishSaving();
    }
  }

  @override
  Widget build(BuildContext context) => Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.keyN, control: true):
                _AddTaskIntent(),
            SingleActivator(LogicalKeyboardKey.keyK, control: true):
                _SearchIntent(),
            SingleActivator(LogicalKeyboardKey.keyL, control: true):
                _OpenLessonIntent(),
          },
          child: Actions(
            actions: {
              _AddTaskIntent: CallbackAction<_AddTaskIntent>(onInvoke: (_) {
                if (!saving) _addTask();
                return null;
              }),
              _SearchIntent: CallbackAction<_SearchIntent>(onInvoke: (_) {
                if (!saving) _openShortcut('search');
                return null;
              }),
              _OpenLessonIntent:
                  CallbackAction<_OpenLessonIntent>(onInvoke: (_) {
                if (!saving) _openShortcut('open_lesson');
                return null;
              }),
            },
            child: Focus(autofocus: true, child: _moduleScaffold(context)),
          ));

  Widget _moduleScaffold(BuildContext context) {
    final index = int.tryParse(widget.moduleId.split('_').last) ?? 0;
    if (widget.moduleId == HomeRouteKeys.learnerBoard) {
      return LearnerDashboardScreen(
          store: widget.store, onSearch: widget.onSearch);
    }
    return Scaffold(
        appBar: AcademyAppBar(title: Text(widget.title), actions: [
          PopupMenuButton<String>(
              constraints: const BoxConstraints(
                  minWidth: 210, maxWidth: 350, maxHeight: 430),
              position: PopupMenuPosition.under,
              tooltip: 'الأدوات التعليمية',
              icon: const Icon(Icons.apps_rounded),
              onSelected: (id) => _openShortcut(id),
              itemBuilder: (_) => [
                    AcademyPremiumMenu.action<String>(
                        'day', 'يومي الدراسي الذكي', Icons.today_rounded),
                    AcademyPremiumMenu.action<String>(
                        'goals', 'أهدافي التعليمية', Icons.flag_rounded),
                    AcademyPremiumMenu.action<String>(
                        'resume', 'متابعة المحتوى', Icons.play_circle_outline),
                    AcademyPremiumMenu.action<String>('doctor', 'صحة البيانات',
                        Icons.health_and_safety_outlined),
                  ]),
          IconButton(
              tooltip: 'إعادة قراءة المهام والمواعيد والإنجازات',
              icon: _refreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded),
              onPressed: saving || _refreshing ? null : _refresh),
        ]),
        floatingActionButton: autoHideFab(
            !unreadable.contains(StudyPlan.key) && (index == 4 || index == 5)
                ? FloatingActionButton.extended(
                    onPressed: saving ? null : _addTask,
                    icon: const Icon(Icons.add),
                    label: const Text('مهمة جديدة'))
                : null),
        body: Column(children: [
          if (unreadable.isNotEmpty)
            MaterialBanner(
                content: Text(
                    'بعض مصادر البيانات غير صالحة (${unreadable.length}). لم نعدلها؛ الوظائف المرتبطة بها للقراءة فقط.'),
                leading: const Icon(Icons.warning_amber_outlined),
                actions: [
                  TextButton(
                      onPressed: _refresh, child: const Text('إعادة القراءة'))
                ]),
          Expanded(child: _moduleBody(index)),
        ]));
  }

  Widget _moduleBody(int id) {
    try {
      return switch (id) {
        1 => _overview(),
        2 => _metrics(),
        3 => _progress(),
        4 => _today(),
        5 => _urgent(),
        6 => _activity(),
        7 => _recommendations(),
        8 => _shortcuts(),
        _ => const Center(
            child: Text('هذا العنصر ليس ضمن أنظمة الرئيسية الثمانية.')),
      };
    } catch (_) {
      // Show a recovery action instead of allowing one invalid collection to
      // crash the complete module. Never overwrite unreadable records.
      return _page([
        const HorizonNotice(
            icon: Icons.warning_amber_outlined,
            title: 'تعذر تجهيز هذا النظام',
            body:
                'قد تتضمن البيانات المحفوظة سجلات غير متوافقة. لم تُحذف أي بيانات.',
            isError: true),
        FilledButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة'))
      ]);
    }
  }

  Widget _page(List<Widget> children) => LayoutBuilder(builder: (context, box) {
        // Reading width should not grow indefinitely on large monitors; phones
        // retain comfortable gutters and the original scrollable hierarchy.
        final margin = box.maxWidth < 600 ? 12.0 : 24.0;
        final outer = box.maxWidth > 1240 ? (box.maxWidth - 1240) / 2 : 0.0;
        return HorizonListView.children(
            padding:
                EdgeInsets.fromLTRB(margin + outer, 18, margin + outer, 92),
            children: children);
      });

  Widget _heading(String title, {String? subtitle}) =>
      HorizonSectionHeader(title: title, subtitle: subtitle);

  Widget _metric(String title, String value, IconData icon,
          {String? subtitle}) =>
      _CompactMetric(title: title, value: value, icon: icon, hint: subtitle);

  /// Two columns on phones, three on wide screens, so every metric has the same
  /// width and the numbers never stack on top of each other.
  Widget _metricGrid(List<Widget> tiles) =>
      LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth >= 560 ? 3 : 2;
        final width = (box.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final tile in tiles) SizedBox(width: width, child: tile),
        ]);
      });

  Widget _progressBar(String title, int completed, int total) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$title — $completed من $total'),
        const SizedBox(height: 7),
        LinearProgressIndicator(
            value: DashboardActivity.ratio(completed, total), minHeight: 9),
      ]));

  Widget _hero(String title, String subtitle, IconData icon) =>
      HorizonHero(title: title, subtitle: subtitle, icon: icon);

  Color? _tileTint(String id) {
    final colors = preferences['cardColors'];
    if (colors is! Map) return null;
    final raw = colors[id]?.toString() ?? '';
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(raw)) return null;
    final argb = int.tryParse('FF$raw', radix: 16);
    return argb == null ? null : Color(argb);
  }

  Widget _tile(String id, Widget child) {
    final customTint = _tileTint(id);
    final minHeight =
        ((preferences['cardMinHeights'] as Map?)?[id] as num?)?.toDouble() ??
            0.0;
    final tint = customTint ?? Theme.of(context).colorScheme.primary;
    final density = HomeLayout.forWidth(
                preferences, MediaQuery.sizeOf(context).width)['layoutDensity']
            ?.toString() ??
        'comfortable';
    final style = preferences['cardStyles'] is Map
        ? (preferences['cardStyles'] as Map)[id]?.toString() ?? 'soft'
        : 'soft';
    final scales = preferences['cardScale'];
    final scale = scales is Map && scales[id] is num
        ? (scales[id] as num).toDouble().clamp(.85, 1.3).toDouble()
        : 1.0;
    final padding = switch (density) {
      'airy' => 23.0,
      'balanced' => 15.0,
      'compact' => 11.0,
      'ultra' => 8.0,
      _ => 14.0,
    };
    final cardTitles = preferences['cardTitles'];
    final customTitle = cardTitles is Map ? cardTitles[id]?.toString() : null;
    final cardIcons = preferences['cardIcons'];
    final iconKey = cardIcons is Map ? cardIcons[id]?.toString() : null;
    final visibleLabel = customTitle != null && customTitle.isNotEmpty;
    final gradientStrength =
        ((preferences['cardGradients'] as Map?)?[id] as num?)?.toDouble() ?? 0;
    final shadowStrength =
        ((preferences['cardShadows'] as Map?)?[id] as num?)?.toDouble() ?? 0;
    Color? channel(String key) =>
        HomeCardPalette.customColor((preferences[key] as Map?)?[id]);
    final backgroundColor = HomeCardPalette.background(
        tint: tint,
        customized: customTint != null,
        style: style,
        brightness: Theme.of(context).brightness,
        surface: Theme.of(context).colorScheme.surfaceContainerLow);
    final opacity =
        ((preferences['cardOpacity'] as Map?)?[id] as num?)?.toDouble() ?? 1;
    final angle = ((preferences['cardGradientAngles'] as Map?)?[id] as num?)
            ?.toDouble() ??
        135;

    return HorizonPanel(
        padding: EdgeInsets.zero,
        elevation: style == 'soft' ? (widget.appearance.glass ? 3 : 1) : 0,
        color: backgroundColor.withValues(alpha: opacity),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(preferences['cardCorners'] is Map && (preferences['cardCorners'] as Map)[id] is num
                ? ((preferences['cardCorners'] as Map)[id] as num).toDouble()
                : widget.appearance.radius),
            side: BorderSide(
                color: channel('cardBorderColors') ??
                    HomeCardPalette.border(
                        tint: tint,
                        customized: customTint != null,
                        style: style),
                width: style == 'outlined' ? 1.6 : 1)),
        child: DecoratedBox(
            decoration: BoxDecoration(
                gradient: HomeCardPalette.advancedGradient(
                    start: tint,
                    end: channel('cardGradientEnds') ?? tint,
                    intensity: gradientStrength,
                    degrees: angle),
                boxShadow: PerformanceScope.of(context).useLargeShadows
                    ? HomeCardPalette.shadows(
                        tint: tint, intensity: shadowStrength)
                    : const [],
                borderRadius: BorderRadius.circular(
                    preferences['cardCorners'] is Map && (preferences['cardCorners'] as Map)[id] is num
                        ? ((preferences['cardCorners'] as Map)[id] as num).toDouble()
                        : widget.appearance.radius)),
            child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Padding(
                    padding: EdgeInsets.all(padding * scale),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (visibleLabel || iconKey != null) ...[
                        Row(children: [
                          if (iconKey != null)
                            Icon(CatalogVisuals.icon(iconKey),
                                color: channel('cardIconColors') ?? tint,
                                size: 20),
                          if (iconKey != null) const SizedBox(width: 7),
                          if (visibleLabel)
                            Expanded(
                                child: Text(customTitle,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                            color: channel('cardTextColors') ??
                                                tint,
                                            fontWeight: FontWeight.bold))),
                        ]),
                        const SizedBox(height: 9),
                      ],
                      child,
                    ])))));
  }

  /// Card header: a tinted icon badge, a bold title and one compact action on the
  /// trailing edge, so every card header sits on the same line and reads the same.
  Widget _tileTitle(String title, IconData icon,
      {VoidCallback? onTap, String? action}) {
    final theme = Theme.of(context);
    return Row(children: [
      Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: .12),
              borderRadius: AcademyDesignMetrics.scaled(context, 12)),
          child: Icon(icon, color: theme.colorScheme.primary, size: 20)),
      const SizedBox(width: 10),
      Expanded(
          child: Text(title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800))),
      if (onTap != null)
        TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10)),
            child: Text(action ?? 'المزيد')),
    ]);
  }

  Widget _overview() {
    final layoutPrefs =
        HomeLayout.forWidth(preferences, MediaQuery.sizeOf(context).width);
    final now = DateTime.now();
    final visible = HomeLayout.normalize(layoutPrefs['layoutCards'])
        .where((id) => HomeCardVisibility.isVisible(
            preferences['cardVisibilityRules'], id, now))
        .where((id) {
      final rule = (preferences['cardContextRules'] as Map?)?[id];
      return rule == 'tasks'
          ? plan.isNotEmpty
          : rule == 'no_tasks'
              ? plan.isEmpty
              : rule == 'assessments'
                  ? history.isNotEmpty
                  : true;
    }).toList();
    final summary = HomeOverview.summary(
        nodes: nodes, progress: progress, plan: plan, assessments: history);
    final focus = HomeFocus.overview(focusHistory, now);
    final suggestions = HomeDecisions.withGoals(
        ranked: HomeIntelligence.rank(
            tasks: plan,
            nodes: nodes,
            progress: progress,
            subjects: AssessmentInsights.bySubject(history),
            reviewLessons: LessonReviewRecommendations.fromHistory(
                history: history, links: contentLinks, nodes: nodes),
            now: now),
        goals: goals,
        tasks: plan,
        progress: progress,
        focus: focusHistory,
        assessments: history,
        now: now);
    final capacity = HomeDecisions.capacity(
        tasks: plan,
        dailyMinutes: preferences['dailyGoalMinutes'] as int,
        now: now);
    final due = HomeHub.tasksForDay(plan, now);
    final alerts = HomeAlerts.upcoming(
        plan: plan, sessions: sessions, snoozes: alertSnoozes, now: now);
    final upcoming =
        StudyPlanner.upcoming(sessions, now, days: 7).take(2).toList();
    final upcomingAcademic = AcademicCalendar.occurrences(
            academicEvents, now, now.add(const Duration(days: 7)))
        .take(2)
        .toList();
    final events = HomeHub.activity(
        tasks: plan,
        progress: progress,
        nodes: nodes,
        assessments: history,
        focus: focusHistory,
        limit: 3);
    final goal = preferences['dailyGoalMinutes'] as int;
    final total = HomeFocus.overview(focusHistory, now)['todaySeconds'] ?? 0;
    final day = now.hour < 12
        ? 'صباح الخير'
        : now.hour < 18
            ? 'مساء الخير'
            : 'ليلة هادئة';
    Widget card(String id) {
      switch (id) {
        case 'custom_1':
        case 'custom_2':
        case 'custom_3':
        case 'custom_4':
          final title = (preferences['cardTitles'] as Map?)?[id]?.toString() ??
              HomeLayout.labels[id]!;
          final content =
              (preferences['customCardContent'] as Map?)?[id]?.toString() ?? '';
          final kind =
              (preferences['customCardKinds'] as Map?)?[id]?.toString() ??
                  'note';
          final lines = content
              .split('\n')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .take(12)
              .toList();
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                if (content.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  if (kind == 'checklist')
                    ...lines.map((line) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.check_box_outline_blank,
                                  size: 18),
                              const SizedBox(width: 8),
                              Expanded(child: Text(line)),
                            ])))
                  else if (kind == 'metric')
                    Text(content,
                        style: Theme.of(context).textTheme.headlineMedium,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis)
                  else if (kind == 'quote')
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.format_quote_outlined),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(content,
                                  style:
                                      Theme.of(context).textTheme.bodyLarge)),
                        ])
                  else
                    Text(content),
                ],
              ]));
        case 'welcome':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _hero(
                    '$day ✨',
                    'هذه مساحتك الدراسية: خطة واضحة، وتقدم مرئي، وتحكم كامل في تجربة الرئيسية.',
                    Icons.waving_hand_outlined),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                      child: Text(
                          'عدّل ترتيب البطاقات وألوانها وإظهارها كما تريد.',
                          style: Theme.of(context).textTheme.bodySmall)),
                  IconButton(
                      tooltip: 'تخصيص الصفحة',
                      onPressed: () =>
                          _open(HomeLayoutEditorScreen(store: widget.store)),
                      icon: const Icon(Icons.dashboard_customize_outlined))
                ]),
              ]));
        case 'recommendation':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('بماذا أبدأ الآن؟', Icons.auto_awesome_outlined,
                    onTap: () => _open(HomeCoachScreen(store: widget.store)),
                    action: 'خطتي الذكية'),
                if (suggestions.isEmpty)
                  const Text(
                      'أضف خطة دراسية أو ابدأ درساً لاقتراح خطوات دقيقة.'),
                if (capacity['overloaded'] == true)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                          'تنبيه وقت: مهام الأيام السبعة القادمة تحتاج إلى نحو ${capacity['requiredMinutes']} دقيقة،'
                          ' مقابل ${capacity['availableMinutes']} دقيقة متاحة حسب هدفك اليومي. راجع جدولك.',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
                if (suggestions.isNotEmpty) ...[
                  Text(suggestions.first['title']?.toString() ?? ''),
                  Text(suggestions.first['reason']?.toString() ?? '',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                      onPressed: () => _open(HomeFocusScreen(
                          store: widget.store,
                          suggestedTitle:
                              suggestions.first['title']?.toString(),
                          suggestedTaskId: suggestions.first['type'] == 'task'
                              ? suggestions.first['id']?.toString()
                              : null)),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('ابدأ جلسة دراسة')),
                ],
              ]));
        case 'summary':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('مؤشرات الإنجاز', Icons.insights_outlined,
                    onTap: () => _open(HomeModuleScreen(
                        store: widget.store,
                        appearance: widget.appearance,
                        moduleId: 'section_01_item_02',
                        title: 'مؤشرات الأداء'))),
                if (preferences['compactCards'] == true)
                  HorizonFlow(spacing: 8, runSpacing: 6, children: [
                    HorizonInfoChip(
                        label: Text(
                            'الدروس ${summary['lessonsDone']}/${summary['lessons']}')),
                    HorizonInfoChip(
                        label: Text(
                            'المهام ${summary['tasksDone']}/${summary['tasks']}')),
                    HorizonInfoChip(
                        label: Text('المتأخرة ${summary['overdue']}')),
                    HorizonInfoChip(
                        label: Text('التقييمات ${summary['assessments']}')),
                  ])
                else
                  _metricGrid([
                    _metric(
                        'الدروس',
                        '${summary['lessonsDone']}/${summary['lessons']}',
                        Icons.school_outlined),
                    _metric(
                        'المهام',
                        '${summary['tasksDone']}/${summary['tasks']}',
                        Icons.task_alt),
                    _metric('متأخرة', '${summary['overdue']}',
                        Icons.warning_amber_outlined),
                    _metric('تقييمات', '${summary['assessments']}',
                        Icons.fact_check_outlined),
                  ]),
              ]));
        case 'today':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('خطة اليوم', Icons.today_outlined,
                    onTap: () => _open(HomeModuleScreen(
                        store: widget.store,
                        appearance: widget.appearance,
                        moduleId: 'section_01_item_04',
                        title: 'خطة اليوم'))),
                if (due.isEmpty)
                  const HorizonInlineEmpty('لا توجد مهام اليوم.'),
                for (final task in due.take(3))
                  CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(task['title']?.toString() ?? 'مهمة',
                          maxLines: 2),
                      value: task['done'] == true,
                      onChanged:
                          saving ? null : (v) => _complete(task, v == true)),
                TextButton.icon(
                    onPressed: _addTask,
                    icon: const Icon(Icons.add),
                    label: const Text('مهمة جديدة')),
              ]));
        case 'focus':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('الوقت الدراسي الفعلي', Icons.timer_outlined,
                    onTap: () => _open(HomeFocusScreen(store: widget.store)),
                    action: 'المؤقت'),
                _progressBar('هدف اليوم ($goal دقيقة)', (total ~/ 60), goal),
                Text(
                    'اليوم: ${(total / 60).toStringAsFixed(1)} دقيقة • هذا الأسبوع: ${((focus['weekSeconds'] ?? 0) / 60).toStringAsFixed(1)} دقيقة'),
                const SizedBox(height: 8),
                Text('من جلسات المؤقت المسجلة، وليس المدد المخططة.',
                    style: Theme.of(context).textTheme.bodySmall),
                Row(children: [
                  const Expanded(child: Text('هدف التركيز اليومي')),
                  SizedBox(
                      width: 164,
                      child: AcademySelectField<int>(
                          label: 'دقائق اليوم',
                          icon: Icons.timer_outlined,
                          value: goal,
                          options: {
                            for (final n
                                in ({
                              10,
                              15,
                              30,
                              45,
                              60,
                              90,
                              120,
                              180,
                              240,
                              480,
                              goal
                            }.toList()
                                  ..sort()))
                              n: '$n دقيقة'
                          },
                          enabled: !saving,
                          onChanged: (value) {
                            if (value != null) {
                              _writeSettings({
                                ...preferences,
                                'dailyGoalMinutes': value,
                                'dailyGoalSeconds': value * 60
                              });
                            }
                          })),
                ]),
              ]));
        case 'alerts':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle(
                    'التذكيرات القادمة', Icons.notifications_active_outlined,
                    onTap: () => _open(HomeAlertsScreen(store: widget.store))),
                if (alerts.isEmpty)
                  const HorizonInlineEmpty(
                      'لا توجد تذكيرات في الأيام السبعة القادمة.'),
                for (final alert in alerts.take(3))
                  HorizonListRow(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(alert['overdue'] == true
                          ? Icons.warning_amber
                          : Icons.event),
                      title: Text(alert['title']?.toString() ?? ''),
                      subtitle: Text(alert['due']?.toString() ?? '')),
              ]));
        case 'progress':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('تقدم المسارات', Icons.school_outlined,
                    onTap: () => _open(HomeModuleScreen(
                        store: widget.store,
                        appearance: widget.appearance,
                        moduleId: 'section_01_item_03',
                        title: 'متابعة التقدم'))),
                _progressBar('عناصر مكتملة', summary['lessonsDone'] ?? 0,
                    summary['lessons'] ?? 0),
              ]));
        case 'calendar':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('جلسات التقويم القادمة', Icons.event_outlined,
                    onTap: () =>
                        _open(StudyPlannerScreen(store: widget.store))),
                if (upcoming.isEmpty && upcomingAcademic.isEmpty)
                  const HorizonInlineEmpty(
                      'لا توجد جلسات أو مواعيد أكاديمية خلال سبعة أيام.'),
                for (final event in upcomingAcademic)
                  HorizonListRow(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.event_available_outlined),
                      title: Text(event['title']?.toString() ?? 'موعد أكاديمي'),
                      subtitle: Text(
                          'التقويم الأكاديمي · ${DateTime.parse(event['instanceStartUtc'] as String).toLocal()}')),
                for (final event in upcoming)
                  HorizonListRow(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.schedule_outlined),
                      title: Text(event['title']?.toString() ?? 'جلسة'),
                      subtitle: Text(event['startsAt']?.toString() ?? '')),
              ]));
        case 'activity':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('آخر الإنجازات', Icons.history_outlined,
                    onTap: () => _open(HomeModuleScreen(
                        store: widget.store,
                        appearance: widget.appearance,
                        moduleId: 'section_01_item_06',
                        title: 'آخر نشاط'))),
                if (events.isEmpty)
                  const HorizonInlineEmpty('لا توجد أحداث حديثة مؤرخة.'),
                for (final event in events)
                  HorizonListRow(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(event['title']?.toString() ?? ''),
                      subtitle:
                          Text(HomeHub.localTimestamp(event['timestamp']))),
              ]));
        case 'smart_day':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('يومي الدراسي الذكي', Icons.route_outlined,
                    onTap: () => _open(HomeJourneyScreen(store: widget.store)),
                    action: 'افتح رحلتي'),
                Text(journeys.isEmpty
                    ? 'جهّز خطة يومية قصيرة وتابع خطواتها واحدة تلو الأخرى.'
                    : 'لديك ${journeys.length} رحلات محفوظة. تابع الجلسات وراجع ما أنجزته.'),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                    onPressed: () =>
                        _open(HomeJourneyScreen(store: widget.store)),
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('ابدأ يومي الدراسي')),
              ]));
        case 'goals':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('أهدافي التعليمية', Icons.flag_outlined,
                    onTap: () => _open(HomeGoalsScreen(store: widget.store))),
                Text(
                    'أهداف نشطة: ${goals.where((g) => g['archived'] != true).length}'),
                for (final goal
                    in goals.where((g) => g['archived'] != true).take(2))
                  HorizonListRow(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.track_changes),
                      title: Text(goal['title'].toString()),
                      subtitle: Text(
                          '${HomeGoals.metrics[goal['metric']]} • الهدف ${goal['target']}')),
                TextButton.icon(
                    onPressed: () =>
                        _open(HomeGoalsScreen(store: widget.store)),
                    icon: const Icon(Icons.add),
                    label: const Text('إدارة الأهداف')),
              ]));
        case 'resume':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('أكمل من نقطة توقفك', Icons.bookmark_added_outlined,
                    onTap: () => _open(HomeResumeScreen(store: widget.store))),
                if (bookmarks.isEmpty)
                  const Text('سجّل نقطة توقف في كتاب أو درس أو محاضرة.'),
                for (final p in HomeResume.recent(bookmarks, max: 2))
                  HorizonListRow(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(p['title'].toString()),
                      subtitle: Text('${p['position']} من ${p['total']}')),
              ]));
        case 'quick_actions':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('مركز الإجراءات السريعة', Icons.bolt_outlined),
                Wrap(spacing: 7, runSpacing: 7, children: [
                  ActionChip(
                      avatar: const Icon(Icons.add_task, size: 18),
                      label: const Text('مهمة جديدة'),
                      onPressed: _addTask),
                  ActionChip(
                      avatar: const Icon(Icons.timer_outlined, size: 18),
                      label: const Text('التركيز'),
                      onPressed: () =>
                          _open(HomeFocusScreen(store: widget.store))),
                  ActionChip(
                      avatar: const Icon(Icons.route_outlined, size: 18),
                      label: const Text('رحلتي'),
                      onPressed: () =>
                          _open(HomeJourneyScreen(store: widget.store))),
                  ActionChip(
                      avatar: const Icon(Icons.bookmark_outline, size: 18),
                      label: const Text('متابعة محتوى'),
                      onPressed: () =>
                          _open(HomeResumeScreen(store: widget.store))),
                  ActionChip(
                      avatar: const Icon(Icons.flag_outlined, size: 18),
                      label: const Text('أهدافي'),
                      onPressed: () =>
                          _open(HomeGoalsScreen(store: widget.store))),
                  ActionChip(
                      avatar: const Icon(Icons.auto_stories_outlined, size: 18),
                      label: const Text('ملخصاتي'),
                      onPressed: () =>
                          _open(KnowledgeStudioScreen(store: widget.store))),
                  ActionChip(
                      avatar: const Icon(Icons.event_outlined, size: 18),
                      label: const Text('التقويم'),
                      onPressed: () =>
                          _open(AcademicCalendarScreen(store: widget.store))),
                ]),
              ]));
        case 'health':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('صحة البيانات', Icons.health_and_safety_outlined,
                    onTap: () => _open(HomeDoctorScreen(store: widget.store)),
                    action: 'فحص'),
                const Text(
                    'فحص محلي دون حذف أو استبدال سجلات. لا يحل محل اختبار Android.'),
              ]));
        case 'shortcuts':
          return _tile(
              id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _tileTitle('اختصاراتي', Icons.apps_outlined,
                    onTap: () => _open(HomeModuleScreen(
                        store: widget.store,
                        appearance: widget.appearance,
                        moduleId: 'section_01_item_08',
                        title: 'اختصارات مخصصة'))),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final link
                      in (preferences['shortcuts'] as List).cast<String>())
                    ActionChip(
                        label: Text(shortcutNames[link] ?? link),
                        onPressed: () => _openShortcut(link)),
                ]),
              ]));
      }
      return const SizedBox.shrink();
    }

    return _page([
      Row(children: [
        Expanded(
            child: Text('مركز القيادة التعليمية',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800))),
        IconButton(
            tooltip: 'مصمم الواجهة',
            icon: const Icon(Icons.tune_outlined),
            onPressed: () => _open(HomeLayoutEditorScreen(store: widget.store)))
      ]),
      if (visible.isEmpty)
        const _EmptyBlock(
            'أخفيت كل البطاقات. افتح مصمم الواجهة لإعادة إظهارها.'),
      LayoutBuilder(builder: (context, constraints) {
        final gap = (layoutPrefs['layoutGap'] is num
                ? (layoutPrefs['layoutGap'] as num).toDouble()
                : 12.0)
            .clamp(4.0, 30.0);
        final cols = (layoutPrefs['layoutColumns'] is int
                ? layoutPrefs['layoutColumns'] as int
                : 0)
            .clamp(0, 4);
        final fitting = constraints.maxWidth >= 1060
            ? 4
            : constraints.maxWidth >= 780
                ? 3
                : constraints.maxWidth >= 620
                    ? 2
                    : 1;
        final actualCols =
            cols == 0 ? fitting : (cols < fitting ? cols : fitting);
        final widths = layoutPrefs['cardWidth'];
        const featureCards = {'welcome', 'smart_day', 'quick_actions'};
        bool isHalf(String id) =>
            actualCols > 1 &&
            (widths is Map && widths[id] == 'half' ||
                (widths is Map &&
                    widths[id] != 'full' &&
                    !featureCards.contains(id)));
        // Cards that share a row stretch to the same height, so the dashboard
        // reads as an ordered grid instead of a staggered mosaic.
        final rows = <Widget>[];
        final pending = <String>[];
        void flush() {
          if (pending.isEmpty) return;
          rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < pending.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(child: card(pending[i])),
            ]
          ]));
          pending.clear();
        }

        for (final id in visible) {
          if (isHalf(id)) {
            pending.add(id);
            if (pending.length == actualCols) flush();
          } else {
            flush();
            rows.add(card(id));
          }
        }
        flush();
        final dynamicCards =
            HomeDynamicCards.normalize(preferences['dynamicCards']);
        final positionedTiles = <String, Widget>{};
        final dynamicPending = <Widget>[];
        final dynamicPendingUnits = <int>[];
        var pendingUnits = 0;
        void flushDynamic() {
          if (dynamicPending.isEmpty) return;
          rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < dynamicPending.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(flex: dynamicPendingUnits[i], child: dynamicPending[i]),
            ],
          ]));
          dynamicPending.clear();
          dynamicPendingUnits.clear();
          pendingUnits = 0;
        }

        // Each device can have its own drag-and-drop card order; legacy
        // collections preserve the exact order saved by older versions.
        final device = constraints.maxWidth < 600
            ? 'phone'
            : constraints.maxWidth < 1024
                ? 'tablet'
                : 'desktop';
        final useCanvas = StudioFreeCanvas.enabled(
            preferences['studioCanvasLayouts'], device);
        final visibleCanvasCards = <Map<String, dynamic>>[];
        for (final entry
            in HomeDynamicCards.orderedCards(dynamicCards, device)) {
          if (!HomeDynamicCards.visibleForContext(entry, DateTime.now(),
              hasTasks: plan.isNotEmpty, hasResults: history.isNotEmpty)) {
            continue;
          }
          final title = entry['title'].toString();
          final content = entry['body'].toString();
          final kind = entry['kind'].toString();
          final lines =
              content.split('\n').where((e) => e.trim().isNotEmpty).take(20);
          final parts = HomeDynamicCards.components(entry['components']);
          final bg = Color(int.parse(
                  (entry['backgroundColor'] as String).substring(1),
                  radix: 16) |
              0xFF000000);
          final fg = Color(int.parse(
                  (entry['foregroundColor'] as String).substring(1),
                  radix: 16) |
              0xFF000000);
          final bgLum = bg.computeLuminance();
          final fgLum = fg.computeLuminance();
          final gradientEndForContrast = Color(int.parse(
                  (entry['gradientEndColor'] as String).substring(1),
                  radix: 16) |
              0xFF000000);
          final endLuminance = Color.lerp(bg, gradientEndForContrast,
                  (entry['gradientStrength'] as num).toDouble())!
              .computeLuminance();
          final needsCorrection = HomeDynamicCards.needsContrastCorrection(
              startLuminance: bgLum,
              endLuminance: endLuminance,
              foregroundLuminance: fgLum,
              gradientEnabled: (entry['gradientStrength'] as num) > 0);
          final blackMinimum =
              math.min((bgLum + 0.05) / 0.05, (endLuminance + 0.05) / 0.05);
          final whiteMinimum =
              math.min(1.05 / (bgLum + 0.05), 1.05 / (endLuminance + 0.05));
          final textColor = entry['autoContrast'] != false && needsCorrection
              ? (blackMinimum >= whiteMinimum ? Colors.black : Colors.white)
              : fg;
          final align = entry['alignment'] == 'center'
              ? CrossAxisAlignment.center
              : entry['alignment'] == 'end'
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start;
          final gradientStrength =
              (entry['gradientStrength'] as num).toDouble();
          final gradientEnd = Color(int.parse(
                  (entry['gradientEndColor'] as String).substring(1),
                  radix: 16) |
              0xFF000000);
          final angle = (entry['gradientAngle'] as num).toDouble() *
              3.141592653589793 /
              180;
          final alpha = (entry['opacity'] as num).toDouble();
          final tile = Container(
              decoration: BoxDecoration(
                  color: gradientStrength == 0
                      ? bg.withValues(alpha: alpha)
                      : null,
                  gradient: gradientStrength > 0
                      ? LinearGradient(
                          begin: Alignment(
                              -1 * math.cos(angle), -1 * math.sin(angle)),
                          end: Alignment(math.cos(angle), math.sin(angle)),
                          colors: [
                              bg.withValues(alpha: alpha),
                              Color.lerp(bg, gradientEnd, gradientStrength)!
                                  .withValues(alpha: alpha)
                            ])
                      : null,
                  boxShadow: (entry['shadowStrength'] as num) > 0
                      ? [
                          BoxShadow(
                              color: Colors.black.withValues(
                                  alpha: (entry['shadowStrength'] as num)
                                          .toDouble() *
                                      0.3),
                              blurRadius:
                                  (entry['shadowStrength'] as num).toDouble() *
                                      24,
                              offset: Offset(
                                  0,
                                  (entry['shadowStrength'] as num).toDouble() *
                                      8))
                        ]
                      : null,
                  borderRadius: BorderRadius.circular(
                      (entry['cornerRadius'] as num).toDouble())),
              padding: EdgeInsets.all((entry['padding'] as num).toDouble()),
              child: DefaultTextStyle.merge(
                  style: TextStyle(color: textColor),
                  child: IconTheme.merge(
                      data: IconThemeData(color: textColor),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                            minHeight: HomeDynamicCards.heightForDevice(
                                entry, device)),
                        child: Column(crossAxisAlignment: align, children: [
                          Text(title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(color: textColor)),
                          const SizedBox(height: 8),
                          if (parts.isNotEmpty)
                            StudioComponentLayoutView(
                                components: parts,
                                mode: entry['componentLayout'] as String,
                                canvasLayouts: entry['componentCanvasLayouts'],
                                device: device,
                                builder: (part) {
                                  final value =
                                      (part['value'] as num).toDouble();
                                  final text = part['content'].toString();
                                  final partColor = part['customAccent'] == true
                                      ? Color(int.parse(
                                              (part['accentColor'] as String)
                                                  .substring(1),
                                              radix: 16) |
                                          0xFF000000)
                                      : textColor;
                                  final partScale =
                                      (part['fontScale'] as num).toDouble();
                                  Widget styled(Widget child) {
                                    final surface =
                                        part['surfaceEnabled'] == true;
                                    final surfaceColor = Color(int.parse(
                                            (part['surfaceColor'] as String)
                                                .substring(1),
                                            radix: 16) |
                                        0xFF000000);
                                    return Container(
                                        padding: surface
                                            ? const EdgeInsets.all(8)
                                            : EdgeInsets.zero,
                                        decoration: surface
                                            ? BoxDecoration(
                                                color: surfaceColor,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        (part['borderRadius']
                                                                as num)
                                                            .toDouble()))
                                            : null,
                                        child: DefaultTextStyle.merge(
                                            style: TextStyle(
                                                color: partColor,
                                                fontSize: 14 * partScale),
                                            child: IconTheme.merge(
                                                data: IconThemeData(
                                                    color: partColor),
                                                child: child)));
                                  }

                                  if (part['type'] == 'live_chart') {
                                    final counts = <String, int>{
                                      'المهام': plan.length,
                                      'نتائج الاختبارات': history.length
                                    };
                                    final maximum = math.max(
                                        1, counts.values.reduce(math.max));
                                    return styled(Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          for (final item in counts.entries)
                                            Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 5),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                          '${item.key}: ${item.value}',
                                                          style: TextStyle(
                                                              color:
                                                                  partColor)),
                                                      Semantics(
                                                          label:
                                                              '${item.key} ${item.value}',
                                                          child: LinearProgressIndicator(
                                                              value:
                                                                  item.value /
                                                                      maximum,
                                                              color: partColor,
                                                              backgroundColor:
                                                                  partColor
                                                                      .withValues(
                                                                          alpha:
                                                                              0.15))),
                                                    ])),
                                        ]));
                                  }
                                  return styled(() {
                                    switch (part['type']) {
                                      case 'heading':
                                        return Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 4),
                                            child: Text(text,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleLarge
                                                    ?.copyWith(
                                                        color: partColor,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize:
                                                            22 * partScale)));
                                      case 'spacer':
                                        return const SizedBox(height: 20);
                                      case 'bar_chart':
                                        final bars =
                                            HomeDynamicCards.chartBars(text);
                                        return bars.isEmpty
                                            ? const Text(
                                                'أضف بيانات الرسم: الاسم: النسبة')
                                            : Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                    for (final bar in bars)
                                                      Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 5),
                                                          child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              children: [
                                                                Text(
                                                                    '${bar['label']} — ${(bar['value'] as double).round()}%',
                                                                    style: TextStyle(
                                                                        color:
                                                                            partColor)),
                                                                const SizedBox(
                                                                    height: 3),
                                                                Semantics(
                                                                    label:
                                                                        '${bar['label']} ${(bar['value'] as double).round()} بالمئة',
                                                                    child: LinearProgressIndicator(
                                                                        value: (bar['value']
                                                                                as double) /
                                                                            100,
                                                                        color:
                                                                            partColor,
                                                                        backgroundColor:
                                                                            partColor.withValues(alpha: 0.18))),
                                                              ])),
                                                  ]);
                                      case 'image':
                                        final bytes = StudioCardMedia.decode(
                                            part['data']);
                                        return bytes == null
                                            ? const SizedBox.shrink()
                                            : Semantics(
                                                label: text.isEmpty
                                                    ? 'صورة تعليمية'
                                                    : text,
                                                image: true,
                                                child: Image.memory(bytes,
                                                    fit: BoxFit.contain,
                                                    height: 180,
                                                    width: double.infinity,
                                                    errorBuilder: (_, __,
                                                            ___) =>
                                                        const Icon(Icons
                                                            .broken_image_outlined)));
                                      case 'action':
                                        return OutlinedButton.icon(
                                            onPressed: () => Clipboard.setData(
                                                        ClipboardData(
                                                            text: text))
                                                    .then((_) {
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                            const SnackBar(
                                                                content: Text(
                                                                    'تم نسخ محتوى البطاقة')));
                                                  }
                                                }),
                                            icon:
                                                const Icon(Icons.copy_outlined),
                                            label: Text(text.isEmpty
                                                ? 'نسخ النص'
                                                : text));
                                      case 'remote_media':
                                        return StudioRemoteMediaPlayer(
                                            assetId:
                                                part['assetId']?.toString() ??
                                                    '',
                                            alt: text);
                                      case 'cloud_metric':
                                        return StudioCloudMetricTile(
                                            source: part['source'] as String);
                                      case 'live_metric':
                                        return Semantics(
                                            label: text,
                                            child: Text(
                                                HomeDynamicCards.liveMetric(part,
                                                    tasksCount: plan.length,
                                                    resultsCount:
                                                        history.length,
                                                    completedTasks: plan
                                                        .where((task) =>
                                                            task['done'] ==
                                                            true)
                                                        .length,
                                                    averageScore: history.isEmpty
                                                        ? 0
                                                        : history.where((test) => test['percent'] is num).fold<double>(0, (sum, test) => sum + (test['percent'] as num).toDouble()) /
                                                            math.max(
                                                                1,
                                                                history
                                                                    .where((test) =>
                                                                        test['percent']
                                                                            is num)
                                                                    .length)),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .headlineMedium
                                                    ?.copyWith(color: partColor)));
                                      case 'badge':
                                        return Align(
                                            alignment: AlignmentDirectional
                                                .centerStart,
                                            child: Chip(
                                                label: Text(text),
                                                backgroundColor: partColor
                                                    .withValues(alpha: 0.12),
                                                labelStyle: TextStyle(
                                                    color: partColor)));
                                      case 'divider':
                                        return const Divider();
                                      case 'progress':
                                        return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(text),
                                              LinearProgressIndicator(
                                                  value: value / 100),
                                              Text('${value.round()}%')
                                            ]);
                                      case 'metric':
                                        return Text(text,
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(color: partColor));
                                      case 'checklist':
                                        return Row(children: [
                                          const Icon(
                                              Icons.check_box_outline_blank,
                                              size: 18),
                                          const SizedBox(width: 8),
                                          Expanded(child: Text(text))
                                        ]);
                                      case 'quote':
                                        return Row(children: [
                                          const Icon(Icons.format_quote),
                                          const SizedBox(width: 8),
                                          Expanded(child: Text(text))
                                        ]);
                                      default:
                                        return Text(text);
                                    }
                                  }());
                                })
                          else if (kind == 'checklist')
                            ...lines.map((line) => Row(children: [
                                  const Icon(Icons.check_box_outline_blank,
                                      size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(line)),
                                ]))
                          else if (kind == 'metric')
                            Text(content,
                                style:
                                    Theme.of(context).textTheme.headlineMedium)
                          else if (kind == 'quote')
                            Row(children: [
                              const Icon(Icons.format_quote),
                              const SizedBox(width: 8),
                              Expanded(child: Text(content))
                            ])
                          else
                            Text(content),
                        ]),
                      ))));
          // Six-unit responsive packing: 1/3, 1/2, 2/3 and full width.
          // Narrow phones always use a single column for readability.
          final units = actualCols > 1
              ? HomeDynamicCards.adaptiveUnits(
                  entry, MediaQuery.sizeOf(context).width)
              : 6;
          if (useCanvas) {
            positionedTiles[entry['id'] as String] = tile;
            visibleCanvasCards.add(entry);
          } else if (units == 6) {
            flushDynamic();
            rows.add(tile);
          } else {
            if (pendingUnits + units > 6) flushDynamic();
            dynamicPending.add(tile);
            dynamicPendingUnits.add(units);
            pendingUnits += units;
            if (pendingUnits == 6) flushDynamic();
          }
        }
        flushDynamic();
        if (useCanvas && visibleCanvasCards.isNotEmpty) {
          rows.add(StudioFreeCanvasBoard(
            cards: visibleCanvasCards,
            layoutCards: dynamicCards,
            config: preferences['studioCanvasLayouts'],
            device: device,
            tileBuilder: (entry) =>
                positionedTiles[entry['id'] as String] ??
                const SizedBox.shrink(),
          ));
        }
        return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) SizedBox(height: gap),
                rows[i],
              ],
            ]);
      }),
    ]);
  }

  Widget _metrics() {
    final s = HomeOverview.summary(
        nodes: nodes, progress: progress, plan: plan, assessments: history);
    final counts = HomeHub.weeklyCompletions(plan, DateTime.now());
    final subjects = unreadable.contains(AssessmentEngine.historyKey)
        ? <Map<String, dynamic>>[]
        : AssessmentInsights.bySubject(history);
    final lessonsReliable = !unreadable.contains(LearningGraph.key) &&
        !unreadable.contains(LessonProgress.key);
    final planReliable = !unreadable.contains(StudyPlan.key);
    final focusReliable = !unreadable.contains(HomeFocus.historyKey);
    return _page([
      _hero('مؤشرات الأداء', 'بياناتك الدراسية الحالية في لوحات واضحة.',
          Icons.insights),
      if (lessonsReliable &&
          planReliable &&
          (s['lessons'] ?? 0) == 0 &&
          (s['tasks'] ?? 0) == 0)
        HorizonPanel(
            padding: EdgeInsets.zero,
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ابدأ ببناء بياناتك',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      const Text(
                          'الرسوم فارغة لأنك لم تُسجل دروساً أو مهاماً بعد. أضف بيانات فعلية لعرض مؤشرات مفيدة.'),
                      const SizedBox(height: 9),
                      HorizonFlow(spacing: 8, children: [
                        FilledButton.tonalIcon(
                            onPressed: _addTask,
                            icon: const Icon(Icons.add_task),
                            label: const Text('أضف مهمة')),
                        OutlinedButton.icon(
                            onPressed: () =>
                                _open(LearningGraphScreen(store: widget.store)),
                            icon: const Icon(Icons.route_outlined),
                            label: const Text('خريطة المعرفة')),
                      ]),
                    ]))),
      _heading('مصادر الأرقام وطريقة حسابها',
          subtitle:
              'لا تعتبر التقييمات الذاتية دليلاً موضوعياً على إتقان المهارة.'),
      Builder(builder: (context) {
        final evidence = HomeMetricEvidence.fromRecords(
            nodes: nodes,
            progress: progress,
            tasks: plan,
            assessments: history,
            focusHistory: focusHistory,
            unreadable: unreadable,
            now: DateTime.now());
        return LayoutBuilder(builder: (context, box) {
          final width =
              box.maxWidth >= 690 ? (box.maxWidth - 20) / 2 : box.maxWidth;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            for (final metric in evidence)
              SizedBox(width: width, child: MetricEvidenceCard(metric: metric)),
          ]);
        });
      }),
      _heading('معدلات الإنجاز'),
      if (lessonsReliable)
        _progressBar(
            'التقدم في عناصر التعلم', s['lessonsDone'] ?? 0, s['lessons'] ?? 0)
      else
        const _EmptyBlock(
            'مؤشر الدروس غير متاح: سجل التعلم يحتاج إلى إصلاح قبل الحساب.'),
      if (planReliable)
        _progressBar('إنجاز المهام', s['tasksDone'] ?? 0, s['tasks'] ?? 0)
      else
        const _EmptyBlock(
            'مؤشر المهام غير متاح: لا يُعرض صفر بدلاً من مصدر غير صالح.'),
      _heading('مهام سُجل إكمالها هذا الأسبوع'),
      if (!planReliable)
        const _EmptyBlock('التاريخ الأسبوعي غير متاح لحين استعادة مصدر المهام.')
      else
        HorizonPanel(
            padding: EdgeInsets.zero,
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  for (var i = 0; i < 7; i++)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(children: [
                          SizedBox(
                              width: 96,
                              child: Text(DashboardLayout.weekdayNames[i],
                                  maxLines: 1,
                                  softWrap: false,
                                  style:
                                      Theme.of(context).textTheme.labelLarge)),
                          Expanded(
                              child: LinearProgressIndicator(
                                  minHeight: 11,
                                  value: DashboardActivity.ratio(
                                      counts[i],
                                      counts
                                          .reduce((a, b) => a > b ? a : b)
                                          .clamp(1, 99999)
                                          .toInt()))),
                          const SizedBox(width: 10),
                          SizedBox(
                              width: 28,
                              child: Text('${counts[i]}',
                                  textAlign: TextAlign.end)),
                        ])),
                ]))),
      _heading('الوقت الفعلي المسجل هذا الأسبوع',
          subtitle: 'يُحسب من مؤقت التركيز، ولا يُستنتج من الخطة.'),
      if (!focusReliable)
        const _EmptyBlock('إحصاء الوقت غير متاح: سجل المؤقت غير قابل للقراءة.')
      else
        Builder(builder: (context) {
          final seconds = HomeFocus.weeklySeconds(focusHistory, DateTime.now());
          return HorizonPanel(
              padding: EdgeInsets.zero,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    Text(
                        'المجموع: ${(seconds.reduce((a, b) => a + b) / 60).toStringAsFixed(1)} دقيقة'),
                    for (var i = 0; i < 7; i++)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            SizedBox(
                                width: 96,
                                child: Text(DashboardLayout.weekdayNames[i],
                                    maxLines: 1,
                                    softWrap: false,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge)),
                            Expanded(
                                child: LinearProgressIndicator(
                                    value: DashboardActivity.ratio(
                                        seconds[i],
                                        (seconds.reduce(
                                                (a, b) => a > b ? a : b))
                                            .clamp(1, 86400)
                                            .toInt()),
                                    minHeight: 9)),
                            const SizedBox(width: 8),
                            Text('${(seconds[i] / 60).toStringAsFixed(0)} د'),
                          ])),
                  ])));
        }),
      _heading('ملاحظات من عادات الدراسة'),
      if (!planReliable)
        const _EmptyBlock('تحليل عادات الدراسة غير متاح دون سجل مهام صالح.')
      else
        Builder(builder: (context) {
          final patterns = HomeIntelligence.habits(plan);
          return patterns.isEmpty
              ? const _EmptyBlock(
                  'لا توجد بيانات كافية بعد لاكتشاف نمط تأخر متكرر.')
              : Column(children: [
                  for (final note in patterns)
                    HorizonListRow(
                        leading: const Icon(Icons.lightbulb_outline),
                        title: Text(note))
                ]);
        }),
      _heading('معالم الإنجاز الاختيارية',
          subtitle: 'تُحسب من سجلات الدراسة المحلية، '
              'ولا تُخصم المعالم عند انقطاع الدراسة.'),
      if (!planReliable || !lessonsReliable || !focusReliable)
        const _EmptyBlock(
            'معالم الإنجاز مؤجلة: أحد مصادر المؤشرات يحتاج إصلاحاً.')
      else
        Builder(builder: (context) {
          final milestones = HomeMotivation.milestones(
              tasks: plan,
              progress: progress,
              focus: focusHistory,
              now: DateTime.now());
          return Wrap(spacing: 9, runSpacing: 8, children: [
            for (final mark in milestones)
              SizedBox(
                width: 240,
                child: HorizonPanel(
                    padding: EdgeInsets.zero,
                    color: mark['earned'] == true
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Icon(mark['earned'] == true
                                    ? Icons.verified_outlined
                                    : Icons.flag_outlined),
                                const SizedBox(width: 6),
                                Expanded(
                                    child: Text(mark['title'].toString(),
                                        maxLines: 2,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium))
                              ]),
                              const SizedBox(height: 9),
                              LinearProgressIndicator(
                                  value: mark['ratio'] as double),
                              const SizedBox(height: 5),
                              Text('${mark['current']} / ${mark['target']}'),
                            ]))),
              ),
          ]);
        }),
      _heading('التذكر الذاتي حسب المادة',
          subtitle: 'ليست نتائج تصحيح آلي ولا إثباتاً للإتقان.'),
      if (unreadable.contains(AssessmentEngine.historyKey))
        const _EmptyBlock(
            'تحليل التقييم الذاتي غير متاح لأن سجل التقييمات غير صالح.')
      else if (subjects.isEmpty)
        const _EmptyBlock('لا توجد تقييمات ذاتية مصنفة حتى الآن.'),
      for (final row in subjects.take(8))
        HorizonListRow(
            leading: const Icon(Icons.auto_graph_outlined),
            title: Text(row['subject'].toString()),
            subtitle: LinearProgressIndicator(
                value:
                    ((row['percent'] as int) / 100).clamp(0.0, 1.0).toDouble()),
            trailing: Text('${row['percent']}%')),
      OutlinedButton.icon(
          onPressed: () => _open(AssessmentInsightsScreen(store: widget.store)),
          icon: const Icon(Icons.insights_outlined),
          label: const Text('فتح تحليلات التقييم المتقدمة')),
    ]);
  }

  Widget _progress() {
    final all = LessonProgress.counts(nodes, progress);
    final byId = {for (final p in progress) p['id']?.toString(): p['status']};
    final active = nodes.where((n) => byId[n['id']?.toString()] == 1).toList();
    final pending = nodes
        .where((n) =>
            byId[n['id']?.toString()] != 1 && byId[n['id']?.toString()] != 2)
        .take(12)
        .toList();
    return _page([
      _hero('متابعة التقدم', 'راقب دروسك النشطة واستكملها دون مغادرة الرئيسية.',
          Icons.route_outlined),
      _heading('خريطة الإنجاز'),
      _progressBar('العناصر التعليمية المكتملة', all['completed'] ?? 0,
          all['total'] ?? 0),
      HorizonFlow(spacing: 9, children: [
        HorizonInfoChip(label: Text('قيد الدراسة: ${all['active']}')),
        HorizonInfoChip(label: Text('لم تبدأ: ${all['notStarted']}')),
      ]),
      const Text(
          'حالة «مكتمل» تعني تسجيل إنهاء العنصر ولا تثبت إتقان المهارة دون اختبار موضوعي.'),
      _heading('دروس بدأت بها'),
      if (active.isEmpty)
        const _EmptyBlock(
            'ليس لديك عنصر قيد الدراسة. يمكنك البدء من المسارات.'),
      for (final node in active.take(15))
        HorizonListRow(
            leading: const Icon(Icons.timelapse_outlined),
            title: Text(node['title']?.toString() ?? 'درس'),
            subtitle: const Text('قيد الدراسة'),
            trailing: TextButton(
                onPressed: saving ? null : () => _setProgress(node, 2),
                child: const Text('إكمال'))),
      _heading('عناصر يمكنك البدء بها'),
      for (final node in pending)
        HorizonListRow(
            leading: const Icon(Icons.play_circle_outline),
            title: Text(node['title']?.toString() ?? 'عنصر'),
            trailing: TextButton(
                onPressed: saving ? null : () => _setProgress(node, 1),
                child: const Text('ابدأ'))),
      FilledButton.icon(
          onPressed: () => _open(LearningGraphScreen(store: widget.store)),
          icon: const Icon(Icons.account_tree),
          label: const Text('فتح جميع المسارات')),
    ]);
  }

  Widget _taskCard(Map<String, dynamic> task, {bool showDate = false}) =>
      HorizonPanel(
          padding: EdgeInsets.zero,
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                CheckboxListTile(
                    value: task['done'] == true,
                    onChanged:
                        saving ? null : (v) => _complete(task, v == true),
                    secondary: const Icon(Icons.task_alt_outlined),
                    title: Text(task['title']?.toString() ?? 'مهمة دراسية',
                        style: task['done'] == true
                            ? const TextStyle(
                                decoration: TextDecoration.lineThrough)
                            : null),
                    subtitle: Text(
                        '${showDate ? '${task['date']} • ' : ''}${StudyDuration.label(StudyDuration.seconds(task))} مخططة${DayPlanSchedule.start(task) == null ? '' : ' • ${DayPlanSchedule.start(task)!.hour.toString().padLeft(2, '0')}:${DayPlanSchedule.start(task)!.minute.toString().padLeft(2, '0')}'}'),
                    controlAffinity: ListTileControlAffinity.leading),
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: HorizonFlow(alignment: WrapAlignment.end, children: [
                      TextButton.icon(
                          onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => PersistentStudyTimerDialog(
                                  store: widget.store, task: task)),
                          icon: const Icon(Icons.timer_outlined),
                          label: const Text('مؤقت الدراسة')),
                      TextButton.icon(
                          onPressed: saving ? null : () => _reschedule(task),
                          icon:
                              const Icon(Icons.event_repeat_outlined, size: 18),
                          label: const Text('تعديل الموعد'))
                    ])),
              ])));

  Widget _daySectionTitle(String title, IconData icon, String description,
      {Widget? action}) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 3),
        child: LayoutBuilder(builder: (context, box) {
          final label = Row(children: [
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: AcademyDesignMetrics.scaled(context, 14)),
                child: Icon(icon, color: scheme.onPrimaryContainer)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w900)),
                  Text(description,
                      style: Theme.of(context).textTheme.bodySmall),
                ])),
          ]);
          if (box.maxWidth < 580) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  label,
                  if (action != null) ...[const SizedBox(height: 8), action],
                ]);
          }
          return Row(children: [
            Expanded(child: label),
            if (action != null) ...[const SizedBox(width: 12), action]
          ]);
        }));
  }

  Widget _dayEmptyState(
      {required IconData icon,
      required String title,
      required String subtitle,
      required String button,
      required VoidCallback onPressed}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
        decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: .045),
            borderRadius: AcademyDesignMetrics.scaled(context, 18),
            border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: .65))),
        child: Column(children: [
          Icon(icon, size: 40, color: scheme.primary),
          const SizedBox(height: 8),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 5),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 13),
          FilledButton.tonalIcon(
              onPressed: onPressed,
              icon: const Icon(Icons.add_rounded),
              label: Text(button)),
        ]));
  }

  Widget _premiumDayTaskCard(Map<String, dynamic> task) {
    final scheme = Theme.of(context).colorScheme;
    final done = task['done'] == true;
    return AcademyCard(
        margin: const EdgeInsets.only(bottom: 8),
        elevation: 0,
        color: done
            ? scheme.primary.withValues(alpha: .06)
            : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
            borderRadius: AcademyDesignMetrics.scaled(context, 17),
            side: BorderSide(
                color: done
                    ? scheme.primary.withValues(alpha: .25)
                    : scheme.outlineVariant)),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              Checkbox(
                  value: done,
                  onChanged: saving ? null : (v) => _complete(task, v == true)),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(task['title']?.toString() ?? 'مهمة',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            decoration:
                                done ? TextDecoration.lineThrough : null)),
                    Text(
                        '${StudyDuration.label(StudyDuration.seconds(task))} • ${done ? 'مكتملة' : 'جاهزة للإنجاز'} • ${const {
                              'low': 'منخفضة',
                              'normal': 'عادية',
                              'high': 'مرتفعة',
                              'urgent': 'عاجلة'
                            }[task['priority'] ?? 'normal'] ?? 'عادية'}',
                        style: Theme.of(context).textTheme.bodySmall),
                    if ('${task['notes'] ?? ''}'.trim().isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${task['notes']}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall)),
                  ])),
              IconButton(
                  tooltip: 'تحرير المهمة',
                  onPressed: saving ? null : () => _editTask(task),
                  icon: const Icon(Icons.edit_outlined)),
              IconButton(
                  tooltip: 'تعديل تاريخ المهمة',
                  onPressed: saving ? null : () => _reschedule(task),
                  icon: const Icon(Icons.event_repeat_rounded)),
            ])));
  }

  Widget _today() {
    final records = HomeHub.tasksForDay(plan, selectedDate);
    final visibleTasks = TodayTaskQuery.apply(records,
        search: _todaySearch,
        status: _todayStatus,
        priority: _todayPriority,
        order: _todayOrder,
        timeScope: _todayTimeScope,
        referenceDate: selectedDate);
    final stats = HomeHub.dailyStats(plan, selectedDate);
    Future<void> pickDay() async {
      final date = await DayPlanDesign.pickDate(context, selectedDate);
      if (date != null && mounted) setState(() => selectedDate = date);
    }

    return _page([
      PremiumTodaySummary(
          date: selectedDate,
          completed: stats['completed'] ?? 0,
          total: stats['total'] ?? 0,
          plannedMinutes: stats['plannedMinutes'] ?? 0,
          completedMinutes: stats['completedMinutes'] ?? 0,
          plannedSeconds: stats['plannedSeconds'],
          completedSeconds: stats['completedSeconds'],
          onPrevious: () => setState(() =>
              selectedDate = selectedDate.subtract(const Duration(days: 1))),
          onNext: () => setState(
              () => selectedDate = selectedDate.add(const Duration(days: 1))),
          onPickDate: pickDay,
          onSelectDate: (day) => setState(() => selectedDate = day),
          onAdd: _addTask,
          onFocus: () => _open(HomeFocusScreen(store: widget.store)),
          onCoach: () => _open(HomeCoachScreen(store: widget.store))),
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child:
              DayPlanDesign.addTaskButton(onPressed: saving ? null : _addTask)),
      if (_lastRefresh != null)
        Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
                'آخر تحديث محلي: ${_lastRefresh!.hour.toString().padLeft(2, '0')}:${_lastRefresh!.minute.toString().padLeft(2, '0')}',
                style: Theme.of(context).textTheme.bodySmall)),
      Builder(builder: (context) {
        final conflicts =
            HomeScheduleInsights.conflicts(sessions, selectedDate);
        return conflicts.isEmpty
            ? const SizedBox.shrink()
            : HorizonPanel(
                padding: EdgeInsets.zero,
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('تعارضات جلسات المخطط (${conflicts.length})',
                              style: Theme.of(context).textTheme.titleMedium),
                          const Text(
                              'تنبيه للعرض فقط: لم نُعد جدولة أي جلسة تلقائياً.'),
                          for (final conflict in conflicts.take(8))
                            HorizonListRow(
                                leading:
                                    const Icon(Icons.warning_amber_outlined),
                                title: Text(
                                    '${conflict['firstTitle']} × ${conflict['secondTitle']}'),
                                subtitle: Text(
                                    'الفترة المتداخلة: ${conflict['start']} — ${conflict['end']}')),
                        ])));
      }),
      AcademicAppointmentsHub(
        store: widget.store,
        events: academicEvents,
        selectedDate: selectedDate,
        onDateChanged: (day) => setState(() => selectedDate = day),
        onOpenCalendar: () =>
            _open(AcademicCalendarScreen(store: widget.store, initialTab: 0)),
        onRefresh: () {
          if (!_refreshing) _refresh();
        },
      ),
      const SizedBox(height: 14),
      _daySectionTitle('قائمة مهام اليوم', Icons.task_alt_rounded,
          'أنجز مهامك، أعد جدولتها، أو أضف مهمة جديدة',
          action: FilledButton.icon(
              onPressed: saving ? null : _addTask,
              icon: const Icon(Icons.add_rounded),
              label: const Text('مهمة جديدة'))),
      HorizonPanel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: Text('إنجازات اليوم',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800))),
          Text('${stats['completed'] ?? 0} / ${stats['total'] ?? 0}',
              style: Theme.of(context).textTheme.titleMedium),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
            borderRadius: AcademyDesignMetrics.scaled(context, 12),
            child: LinearProgressIndicator(
                minHeight: 10,
                value: records.isEmpty
                    ? 0
                    : records.where((t) => t['done'] == true).length /
                        records.length)),
        const SizedBox(height: 14),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final filter in const [
            ('all', 'الكل', Icons.view_list_rounded),
            ('pending', 'قيد الإنجاز', Icons.pending_actions_rounded),
            ('done', 'المنجزة', Icons.check_circle_rounded)
          ])
            ChoiceChip(
                label: Text(filter.$2),
                avatar: Icon(filter.$3, size: 16),
                selected: _todayStatus == filter.$1,
                onSelected: (_) => setState(() => _todayStatus = filter.$1)),
        ]),
        const SizedBox(height: 10),
        Text('نطاق المواعيد', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final scope in const [
            ('all', 'كل المواعيد'),
            ('overdue', 'المتأخرة'),
            ('today', 'في التاريخ المحدد'),
            ('upcoming', 'القادمة')
          ])
            ChoiceChip(
                label: Text(scope.$2),
                selected: _todayTimeScope == scope.$1,
                onSelected: (_) => setState(() => _todayTimeScope = scope.$1)),
        ]),
        const SizedBox(height: 10),
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: _todaySearchController,
            onChanged: (value) => setState(() => _todaySearch = value),
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                labelText: 'البحث في المهام والملاحظات',
                border: OutlineInputBorder())),
        const SizedBox(height: 9),
        Wrap(spacing: 10, runSpacing: 8, children: [
          AcademyDropdown<String>(
              value: _todayPriority,
              items: const [
                DropdownMenuItem(value: 'all', child: Text('جميع الأولويات')),
                DropdownMenuItem(value: 'urgent', child: Text('عاجلة')),
                DropdownMenuItem(value: 'high', child: Text('مرتفعة')),
                DropdownMenuItem(value: 'normal', child: Text('عادية')),
                DropdownMenuItem(value: 'low', child: Text('منخفضة'))
              ],
              onChanged: (value) =>
                  setState(() => _todayPriority = value ?? 'all')),
          AcademyDropdown<String>(
              value: _todayOrder,
              items: const [
                DropdownMenuItem(
                    value: 'priority', child: Text('ترتيب حسب الأولوية')),
                DropdownMenuItem(
                    value: 'title', child: Text('ترتيب حسب العنوان')),
                DropdownMenuItem(
                    value: 'duration', child: Text('ترتيب حسب المدة')),
                DropdownMenuItem(value: 'date', child: Text('الأقرب موعدًا')),
                DropdownMenuItem(
                    value: 'status', child: Text('غير المنجزة أولًا'))
              ],
              onChanged: (value) =>
                  setState(() => _todayOrder = value ?? 'priority')),
          TextButton.icon(
              onPressed: () => setState(() {
                    _todaySearchController.clear();
                    _todaySearch = '';
                    _todayStatus = 'all';
                    _todayPriority = 'all';
                    _todayOrder = 'priority';
                    _todayTimeScope = 'all';
                  }),
              icon: const Icon(Icons.restart_alt),
              label: const Text('إعادة ضبط الفلاتر')),
        ]),
        const SizedBox(height: 9),
        Text(
            'المعروض: ${visibleTasks.length} من ${records.length} مهمة • المتبقية: ${visibleTasks.where((t) => t['done'] != true).length}',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 9),
        Builder(builder: (context) {
          if (unreadable.contains(HomeFocus.historyKey)) {
            return const HorizonPanel(
                child: Text(
                    'سجل التركيز يحتاج مراجعة؛ لا يمكن حساب الوقت الفعلي بثقة.'));
          }
          final summary = DayPlanFocusReconciliation.analyze(plan, focusHistory,
              day: selectedDate);
          final tasks = summary['tasks'] as List<Map<String, dynamic>>;
          return HorizonPanel(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('مقارنة الخطة بجلسات التركيز المسجلة',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                    'المخطط: ${StudyDuration.label(summary['plannedSeconds'] as int)} • المسجل: ${StudyDuration.label(summary['actualSeconds'] as int)}'),
                const Text(
                    'الوقت الفعلي هنا هو زمن جلسات التركيز المرتبطة صراحةً بالمهمة، وليس إثباتًا مستقلًا للدراسة.'),
                if ((summary['withoutEvidence'] as int) > 0)
                  Text(
                      'مهام دون دليل جلسة مرتبط: ${summary['withoutEvidence']}'),
                if ((summary['duplicateTaskIds'] as int) > 0 ||
                    (summary['duplicateSessions'] as int) > 0 ||
                    (summary['invalidSessions'] as int) > 0 ||
                    (summary['unlinkedSessions'] as int) > 0)
                  Text(
                      'تنبيه جودة البيانات: معرّفات مهام مكررة ${summary['duplicateTaskIds']} • جلسات مكررة ${summary['duplicateSessions']} • جلسات غير صالحة ${summary['invalidSessions']} • جلسات غير مرتبطة ${summary['unlinkedSessions']}',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                for (final task in tasks.take(8))
                  ListTile(
                    dense: true,
                    title: Text(task['title']?.toString() ?? 'مهمة'),
                    subtitle: Text(
                        'المخطط ${StudyDuration.label(task['plannedSeconds'] as int)} • المسجل ${StudyDuration.label(task['actualSeconds'] as int)}'),
                    trailing: Icon(task['hasFocusEvidence'] == true
                        ? Icons.verified_outlined
                        : Icons.info_outline),
                  ),
              ]));
        }),
        Builder(builder: (context) {
          final day = selectedDate;
          final metrics = DayPlanSchedule.dayMetrics(plan, day);
          final timed = DayPlanSchedule.agenda(records, day);
          final issues = DayPlanSchedule.conflictDetails(plan).where((issue) {
            final at = DateTime.tryParse(issue['startsAt']?.toString() ?? '');
            return at != null &&
                at.year == day.year &&
                at.month == day.month &&
                at.day == day.day;
          }).toList();
          String clock(DateTime value) =>
              '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
          return HorizonPanel(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                    child: Text('الجدول الزمني التفصيلي',
                        style: Theme.of(context).textTheme.titleMedium)),
                OutlinedButton.icon(
                    onPressed: saving ? null : _exportDayReport,
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('تصدير CSV')),
              ]),
              const SizedBox(height: 8),
              Text(
                  'مهام اليوم: ${metrics['total']} • منجزة: ${metrics['done']} • بمواعيد: ${metrics['scheduled']}'),
              Text(
                  'المدة المخططة: ${StudyDuration.label(metrics['plannedSeconds']!)} • المنجزة: ${StudyDuration.label(metrics['completedSeconds']!)}'),
              const SizedBox(height: 8),
              if (timed.isEmpty)
                const HorizonInlineEmpty(
                    'لا توجد مهام بساعة محددة لهذا اليوم؛ يمكنك تعيين ساعة ودقيقة لكل مهمة.'),
              for (final task in timed)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.schedule_outlined),
                  title: Text(task['title']?.toString() ?? 'مهمة'),
                  subtitle: Text(
                      '${clock(DayPlanSchedule.start(task)!)} • ${StudyDuration.label(StudyDuration.seconds(task))}'),
                  trailing: TextButton(
                      onPressed: saving ? null : () => _reschedule(task),
                      child: const Text('تغيير الوقت')),
                ),
              if (issues.isNotEmpty) ...[
                const Divider(),
                Text('تعارضات المواعيد: ${issues.length}',
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
                for (final issue in issues.take(8))
                  ListTile(
                    dense: true,
                    title: Text('${issue['firstId']} ↔ ${issue['secondId']}'),
                    subtitle:
                        Text('مدة التداخل: ${issue['overlapSeconds']} ثانية'),
                    trailing: TextButton(
                        onPressed: saving
                            ? null
                            : () {
                                final id = issue['secondId']?.toString();
                                final matches = plan.where(
                                    (row) => row['id']?.toString() == id);
                                if (matches.isNotEmpty) {
                                  _reschedule(matches.first);
                                }
                              },
                        child: const Text('حل التعارض')),
                  ),
              ],
            ],
          ));
        }),
        if (DayPlanSchedule.conflicts(records).isNotEmpty)
          Text(
              'تنبيه: توجد ${DayPlanSchedule.conflicts(records).length} تعارضات زمنية بين المهام المحددة بالساعة؛ راجع المواعيد.',
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (records.isEmpty)
          _dayEmptyState(
              icon: Icons.edit_calendar_rounded,
              title: 'ابدأ بإضافة أول مهمة دراسية',
              subtitle:
                  'حدّد عنوان المهمة ومدتها وتاريخها؛ وستظهر مباشرة في خطة اليوم.',
              button: 'إضافة أول مهمة',
              onPressed: _addTask)
        else if (visibleTasks.isEmpty)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Text(
                  _todayStatus == 'done'
                      ? 'لا توجد مهام منجزة لهذا اليوم بعد.'
                      : 'لا توجد مهام تطابق البحث والتصفية.',
                  textAlign: TextAlign.center))
        else
          for (final task in visibleTasks) _premiumDayTaskCard(task),
      ])),
      HorizonFlow(spacing: 9, runSpacing: 9, children: [
        FilledButton.tonalIcon(
            onPressed: () => _open(HomeCoachScreen(store: widget.store)),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('تنظيم وقتي')),
        FilledButton.tonalIcon(
            onPressed: () => _open(HomeFocusScreen(store: widget.store)),
            icon: const Icon(Icons.timer_rounded),
            label: const Text('جلسة تركيز')),
        OutlinedButton.icon(
            onPressed: () => _open(StudyPlannerScreen(store: widget.store)),
            icon: const Icon(Icons.calendar_month_outlined),
            label: const Text('التقويم والتذكيرات')),
      ]),
    ]);
  }

  Future<void> _proposeRecovery() async {
    try {
      final proposal = HomeRecovery.proposal(
          tasks: plan,
          now: DateTime.now(),
          dailyMinutes: preferences['dailyGoalMinutes'] as int);
      final changes =
          (proposal['movements'] as List).cast<Map<String, dynamic>>();
      if (changes.isEmpty) {
        _message(
            'لا توجد مهام يمكن إعادة توزيعها ضمن السعة المتاحة؛ راجع هدفك اليومي.');
        return;
      }
      if (!mounted) return;
      final accept = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('مراجعة خطة استعادة تنظيم الدراسة'),
                content: SizedBox(
                    width: 500,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(
                              'سيُعاد توزيع ${proposal['assigned']} مهمة متأخرة، '
                              'ولن تتغير ${proposal['unassigned']} مهمة لا تكفيها السعة. '
                              'لن تتغير المهام المستقبلية أو المكتملة.'),
                          const SizedBox(height: 12),
                          for (final item in changes)
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Text(
                                    '${item['title']}: ${item['from']} ← ${item['to']}')),
                          const SizedBox(height: 10),
                          const Text(
                              'قد تتغير جلسات التقويم المرتبطة. لن تُحدّث إشعارات Android '
                              'إلا بعد فتح التقويم وإعادة مزامنتها.',
                              style: TextStyle(fontSize: 12)),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('اعتماد التوزيع'))
                ],
              ));
      if (accept == true && mounted) {
        if (await _writePlan(
            (proposal['plan'] as List).cast<Map<String, dynamic>>())) {
          _message(
              'تم تحديث مواعيد المهام والمواعيد المرتبطة وحفظ سجل التغيير.');
        }
      }
    } catch (e) {
      _message('تعذّر إعداد خطة التعافي: ${describeError(e)}');
    }
  }

  Widget _urgent() {
    final now = DateTime.now();
    final exams = HomeUrgency.upcomingExams(academicEvents, now);
    final escalated = HomeUrgency.escalate(plan, exams, now);
    final subjects = <String, String?>{
      for (final task in plan)
        task['nodeId']?.toString() ?? '':
            RecentActivity.subjectFor(task['nodeId']?.toString() ?? '', nodes),
    };
    final subjectNames =
        (subjects.values.whereType<String>().toSet().toList()..sort());
    if (urgentSubject != 'all' && !subjectNames.contains(urgentSubject)) {
      urgentSubject = 'all';
    }
    final scoped = HomeUrgency.filter(escalated,
        now: now,
        status: urgentStatus,
        subject: urgentSubject == 'all' ? null : urgentSubject,
        subjects: subjects,
        period: urgentPeriod,
        kind: urgentKind);
    final rows = HomeUrgency.rankedOverdue(scoped, now);
    final assessed = UrgentPriorityEngine.assess(escalated, now);
    final prioritySummary = UrgentPriorityEngine.summary(assessed);
    final operations = UrgentOperationsInsights.analyze(plan, now,
        dailyCapacityMinutes: (preferences['dailyGoalMinutes'] as num?)
                ?.toInt()
                .clamp(1, 1440)
                .toInt() ??
            120);
    final ranked = HomeIntelligence.rank(
        tasks: plan,
        nodes: const [],
        progress: const [],
        subjects: const [],
        now: now);
    final byId = {for (final row in ranked) row['id']?.toString(): row};
    final upcoming = scoped.where((t) {
      final date = HomeHub.validDate(t['date']);
      if (date == null || HomeUrgency.isOverdue(t, now)) return false;
      final days = DateTime(date.year, date.month, date.day)
          .difference(DateTime(now.year, now.month, now.day))
          .inDays;
      return days >= 0 && days <= 2;
    }).toList();
    return _page([
      _hero('المهام العاجلة', 'ابدأ بالأقدم، أو أعد جدولة المهمة لتناسب وقتك.',
          Icons.priority_high_outlined),
      if (exams.isNotEmpty) ...[
        _heading('اختبارات خلال 7 أيام (${exams.length})',
            subtitle:
                'المهام المستحقة قبل اختبار قريب تُرفع في القائمة وتُعلَّم بسببها.'),
        for (final exam in exams.take(5))
          HorizonListRow(
              leading: const Icon(Icons.event_note_outlined),
              title: Text(exam['title']?.toString() ?? 'اختبار'),
              subtitle: Text(HomeHub.day(
                  DateTime.parse(exam['instanceStartUtc'].toString())
                      .toLocal()))),
      ],
      ListTile(
          leading: const Icon(Icons.access_time_rounded),
          title: const Text('وقت التذكير اليومي بالمهام المتأخرة'),
          subtitle: Text(
              '${((preferences['overdueDigestHour'] as num?)?.toInt() ?? 18).toString().padLeft(2, '0')}:${((preferences['overdueDigestMinute'] as num?)?.toInt() ?? 0).toString().padLeft(2, '0')}'),
          trailing: const Icon(Icons.edit_calendar_outlined),
          onTap: saving
              ? null
              : () async {
                  final time = await horizonShowTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                          hour: (preferences['overdueDigestHour'] as num?)
                                  ?.toInt() ??
                              18,
                          minute: (preferences['overdueDigestMinute'] as num?)
                                  ?.toInt() ??
                              0));
                  if (time == null) return;
                  await _writeSettings({
                    ...preferences,
                    'overdueDigestHour': time.hour,
                    'overdueDigestMinute': time.minute
                  });
                  // Recompute from persisted preferences only after a successful write.
                  if (widget.store.read(HomeHub.settingsKey) == settingsRaw) {
                    await _syncDigest();
                  }
                }),
      SwitchListTile(
          title: const Text('تذكير يومي بالمهام المتأخرة'),
          subtitle: const Text('تذكير واحد في اليوم، ويُستبدل ولا يتكرر.'),
          value: preferences['overdueDigest'] != false,
          onChanged: (v) async {
            await _writeSettings({...preferences, 'overdueDigest': v});
            await _syncDigest();
          }),
      Builder(builder: (_) {
        final open = plan.where((task) => task['done'] != true).toList();
        final overdue = HomeUrgency.overdueCount(plan, now);
        final soon =
            HomeUrgency.filter(open, now: now, status: 'upcoming').length;
        return Wrap(spacing: 6, runSpacing: 6, children: [
          ActionChip(
              label: Text('متأخرة: $overdue'),
              onPressed: () => setState(() => urgentStatus = 'overdue')),
          ActionChip(
              label: Text('خلال يومين: $soon'),
              onPressed: () => setState(() => urgentStatus = 'upcoming')),
          Chip(
              label: Text('مكتملة اليوم: ${HomeUrgency.doneToday(plan, now)}')),
        ]);
      }),
      _heading('مؤشرات المهام العاجلة'),
      Builder(builder: (_) {
        final open = plan.where((task) => task['done'] != true).toList();
        return HorizonBarChart(
            items: [
              HorizonBarItem(
                  label: 'متأخرة', value: HomeUrgency.overdueCount(plan, now)),
              HorizonBarItem(
                  label: 'خلال يومين',
                  value: HomeUrgency.filter(open, now: now, status: 'upcoming')
                      .length),
              HorizonBarItem(
                  label: 'مكتملة اليوم',
                  value: HomeUrgency.doneToday(plan, now)),
            ],
            onSelected: (index) {
              // Only states represented in the urgent task list have a matching
              // filter. Completed-today is informational, not a fake drill-down.
              if (index == 0) setState(() => urgentStatus = 'overdue');
              if (index == 1) setState(() => urgentStatus = 'upcoming');
            });
      }),
      _heading('مركز تقييم المخاطر والأولويات',
          subtitle:
              'تقييم قابل للتفسير يجمع التأخير وقرب الموعد والاختبارات والتعارضات والمدة؛ لا يغيّر مواعيدك تلقائيًا.'),
      HorizonFlow(spacing: 6, runSpacing: 6, children: [
        HorizonInfoChip(label: Text('حرجة: ${prioritySummary['critical']}')),
        HorizonInfoChip(label: Text('مرتفعة: ${prioritySummary['high']}')),
        HorizonInfoChip(label: Text('متوسطة: ${prioritySummary['medium']}')),
        HorizonInfoChip(
            label: Text('تعارضات: ${prioritySummary['conflicted']}')),
      ]),
      if (assessed.isEmpty)
        const _EmptyBlock('لا توجد مهام عاجلة خلال نافذة التقييم.'),
      for (final item in assessed.take(12))
        HorizonListRow(
          leading: const Icon(Icons.insights_outlined),
          title: Text(
              '${item['title'] ?? 'مهمة'} — ${item['priorityScore']} نقطة'),
          subtitle: Text((item['priorityReasons'] as List).isEmpty
              ? 'لا توجد عوامل خطر إضافية'
              : (item['priorityReasons'] as List).join(' • ')),
        ),
      _heading('مركز العمليات والقدرة الاستيعابية',
          subtitle:
              'توقع أسبوعي يعتمد على مدد المهام غير المنجزة والهدف اليومي؛ لا يغيّر المواعيد تلقائيًا.'),
      HorizonFlow(spacing: 8, runSpacing: 8, children: [
        HorizonInfoChip(label: Text('المتأخرة: ${operations['overdueCount']}')),
        HorizonInfoChip(
            label: Text('المؤجلة: ${operations['postponedCount']}')),
        HorizonInfoChip(label: Text('تعارضات: ${operations['conflicts']}')),
        HorizonInfoChip(
            label: Text(
                'طلب أسبوعي: ${((operations['demandSeconds'] as int) / 3600).toStringAsFixed(1)} ساعة')),
      ]),
      for (final day
          in (operations['daily'] as List).cast<Map<String, dynamic>>())
        HorizonListRow(
            leading: Icon((day['excessSeconds'] as int) > 0
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline),
            title: Text('${day['date']} — ${day['taskCount']} مهام'),
            subtitle: Text(
                'المطلوب: ${((day['demandSeconds'] as int) / 60).toStringAsFixed(1)} دقيقة '
                '• السعة: ${((day['capacitySeconds'] as int) / 60).toStringAsFixed(0)} دقيقة '
                '• الفائض: ${((day['excessSeconds'] as int) / 60).toStringAsFixed(1)} دقيقة')),
      if ((operations['postponeReasons'] as Map).isNotEmpty) ...[
        _heading('أسباب التأجيل المسجلة'),
        for (final reason in (operations['postponeReasons'] as Map).entries)
          HorizonListRow(
              leading: const Icon(Icons.history_toggle_off),
              title: Text(reason.key.toString()),
              subtitle: Text('${reason.value} مهمة')),
      ],
      for (final warning in (operations['warnings'] as List))
        // An icon, not '⚠': the bundled Arabic font has no such glyph.
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.warning_amber_outlined,
                  size: 18, color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 6),
              Expanded(child: Text(warning.toString())),
            ])),
      if ((operations['overdueCount'] as int) > 0)
        FilledButton.tonalIcon(
            onPressed: saving ? null : _proposeRecovery,
            icon: const Icon(Icons.route_outlined),
            label: const Text('مراجعة مقترح التعافي قبل اعتماده')),
      _heading('فلاتر المهام العاجلة'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final entry in const {
          'all': 'الكل',
          'overdue': 'متأخرة',
          'upcoming': 'خلال يومين',
          'escalated': 'مُصعّدة'
        }.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: urgentStatus == entry.key,
              onSelected: (_) => setState(() => urgentStatus = entry.key)),
      ]),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final entry in const {
          'all': 'كل الفترات',
          'week': 'أسبوع',
          'month': 'شهر'
        }.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: urgentPeriod == entry.key,
              onSelected: (_) => setState(() => urgentPeriod = entry.key)),
        for (final entry in const {
          'all': 'كل الأنواع',
          'manual': 'مهام يدوية',
          'learning': 'من الدروس'
        }.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: urgentKind == entry.key,
              onSelected: (_) => setState(() => urgentKind = entry.key)),
      ]),
      if (subjectNames.isNotEmpty)
        AcademySelectField<String>(
            label: 'تصفية المهام حسب المادة',
            icon: Icons.menu_book_outlined,
            value: urgentSubject,
            options: {
              'all': 'كل المواد',
              for (final name in subjectNames) name: name
            },
            onChanged: (v) => setState(() => urgentSubject = v ?? 'all')),
      _heading('مهام متأخرة (${rows.length})',
          subtitle:
              'المهام ذات الساعة المحددة تُحسب بالدقيقة؛ والمهام بلا ساعة تُحسب من اليوم التالي.'),
      if (rows.isNotEmpty)
        FilledButton.tonalIcon(
            onPressed: saving ? null : _proposeRecovery,
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('اقتراح إعادة توزيع المهام المتأخرة')),
      if (rows.isEmpty)
        const _EmptyBlock('ممتاز! لا توجد مهام ذات موعد سابق غير مكتملة.'),
      for (final task in rows.take(100))
        Column(children: [
          if (byId.containsKey(task['id']?.toString()))
            Text('سبب الأولوية: ${byId[task['id']?.toString()]!['reason']}',
                style: Theme.of(context).textTheme.bodySmall),
          if (task['escalatedBy'] != null)
            Text(
                'مُصعّدة بسبب اختبار "${task['escalatedBy']}" خلال ${task['daysToExam']} يوم',
                style: Theme.of(context).textTheme.bodySmall),
          _taskCard(task, showDate: true),
          Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
            if (task['postponeReason'] != null)
              Text('أُجلت: ${task['postponeReason']}',
                  style: Theme.of(context).textTheme.bodySmall),
            TextButton.icon(
                onPressed: saving ? null : () => _postpone(task),
                icon: const Icon(Icons.schedule_send_outlined, size: 18),
                label: const Text('تأجيل مدروس')),
            if ((task['durationSeconds'] as int? ??
                    (task['minutes'] as int? ?? 0) * 60) >=
                2)
              TextButton.icon(
                  onPressed: saving ? null : () => _split(task),
                  icon: const Icon(Icons.call_split, size: 18),
                  label: const Text('تجزئة')),
          ]),
        ]),
      if (rows.length > 100)
        Text(
            'يعرض أول 100 من ${rows.length} مهمة؛ استخدم مخطط الدراسة لعرض البقية.'),
      _heading('مواعيد خلال اليومين القادمين',
          subtitle:
              'يُحترم الموعد المحدد بالساعة والدقيقة، دون افتراض ساعة للمهام القديمة.'),
      if (upcoming.isEmpty) const _EmptyBlock('لا توجد مهام قريبة غير مكتملة.'),
      for (final task in upcoming.take(30)) _taskCard(task, showDate: true),
      _heading('طريقة التعامل مع التأخير'),
      const HorizonListRow(
          leading: Icon(Icons.lightbulb_outline),
          title: Text('ابدأ بالمهمات الأقدم أو أعد جدولتها'),
          subtitle: Text(
              'إكمال المهمة يحدث تقدم الخطة فقط، ولا يغير حالة الدرس الأصلي دون موافقتك.')),
    ]);
  }

  /// Reverses one completion or reschedule when nothing changed the task since; the reason is shown otherwise.
  Future<void> _undoActivity(String eventId) async {
    try {
      final next = HomeActivityView.undo(
          journal: actionEvents,
          plan: plan,
          eventId: eventId,
          now: DateTime.now());
      if (await _writePlan(next)) {
        _message('تم التراجع عن الحدث وحفظ التغيير في سجل الإجراءات.');
      }
    } catch (e) {
      _message(e is FormatException
          ? e.message
          : 'تعذر التراجع: ${describeError(e)}');
    }
  }

  /// Opens the exact stored task in its existing premium editor. No fallback
  /// by title is allowed, and missing/ambiguous sources remain read-only.
  Future<void> _editActivityTask(Map<String, dynamic> event) async {
    final id = event['entityId'];
    if (id is! String || id.isEmpty) return;
    final matches = plan.where((task) => task['id'] == id).toList();
    if (matches.length != 1) {
      _message('مصدر المهمة غير متاح أو غير فريد.');
      return;
    }
    await _editTask(matches.single);
  }

  /// Shows the current local source of an activity entry, or says it is no longer stored.
  void _openActivitySource(Map<String, dynamic> event) {
    final resolved = HomeActivityReference.resolve(
        event: event,
        tasks: plan,
        nodes: nodes,
        progress: progress,
        assessments: history,
        focus: focusHistory);
    horizonShowBottomSheet<void>(
        context: context,
        builder: (_) => SafeArea(
                child: HorizonListView.children(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                  HorizonSectionHeader(
                      title: 'المصدر',
                      icon: Icons.link,
                      subtitle: HomeActivityView.sourceLabel(event)),
                  if (resolved == null)
                    const HorizonNotice(
                        icon: Icons.link_off,
                        title: 'المصدر غير موجود محلياً',
                        body:
                            'لم يعد هذا العنصر محفوظاً هنا، ولن نعرض عنصراً آخر بالاسم نفسه.')
                  else ...[
                    HorizonListRow(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(resolved['title'] ?? 'مصدر'),
                        subtitle: Text(
                            '${resolved['detail'] ?? ''}\n${resolved['source'] ?? ''}'),
                        isThreeLine: true),
                    if (resolved['type'] == 'lesson')
                      FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _open(LessonReadingScreen(
                                store: widget.store,
                                lessonId: resolved['id']!));
                          },
                          icon: const Icon(Icons.menu_book_outlined),
                          label: const Text('فتح الدرس')),
                    if (resolved['type'] == 'assessment')
                      FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _open(AssessmentInsightsScreen(
                                store: widget.store,
                                selectedAttemptId: resolved['id']));
                          },
                          icon: const Icon(Icons.quiz_outlined),
                          label: const Text('فتح المحاولة المحددة')),
                    if (resolved['type'] == 'focus')
                      FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _open(HomeFocusScreen(
                                store: widget.store,
                                selectedSessionId: resolved['id']));
                          },
                          icon: const Icon(Icons.timer_outlined),
                          label: const Text('فتح الجلسة المحددة')),
                    if (resolved['type'] == 'task')
                      FilledButton.icon(
                        onPressed: saving
                            ? null
                            : () {
                                Navigator.of(context).pop();
                                _editActivityTask(event);
                              },
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('فتح المهمة في المحرر'),
                      ),
                  ],
                ])));
  }

  Widget _activity() {
    // A completion can produce both a status record and an action event.
    // Prefer the explicit journal; preserve legacy status-only completions.
    final auditedCompletions = {
      for (final event in actionEvents)
        if (event['kind'] == 'completed') event['entityId']?.toString()
    };
    final entries = HomeHub.activity(
        tasks: plan
            .where(
                (task) => !auditedCompletions.contains(task['id']?.toString()))
            .toList(),
        progress: progress,
        nodes: nodes,
        assessments: history,
        focus: focusHistory);
    final events = [
      ...entries,
      ...actionEvents.map((e) => <String, dynamic>{
            'type': 'action',
            'title': e['title'],
            'timestamp': e['at'],
            'entityId': e['entityId'],
            'eventId': e['id'],
            'kind': e['kind'],
            'deviceLabel': e['platform'] == null
                ? null
                : 'الجهاز: ${HomeDeviceIdentity.platformLabel(e['platform']?.toString())} • ${HomeDeviceIdentity.shortId(e['deviceId']?.toString())}',
            'practiceAt': e['practiceAt'],
            'detail': switch (e['kind']) {
              'created' => 'إضافة مهمة إلى الخطة',
              'completed' => 'اعتماد إكمال مهمة',
              'reopened' => 'إعادة فتح مهمة',
              _ => 'تغيير موعد مهمة',
            },
          }),
    ];
    final chronological = HomeActivityChronology.newestFirst(events);
    final show = preferences['showActivity'] != false;
    final hideAssessments = preferences['hideAssessmentDetails'] == true;
    final masked = HomeActivityView.privacy(chronological,
        hideAssessments: hideAssessments);
    final visible = activityCustomRange == null
        ? HomeActivityView.inPeriod(masked, activityPeriod, DateTime.now())
        : HomeActivityInsights.inDateRange(masked,
            from: activityCustomRange!.start,
            through: activityCustomRange!.end);
    final bySubject = activitySubject == 'all'
        ? visible
        : HomeActivityView.inSubject(visible, activitySubject,
            plan: plan, nodes: nodes);
    final byStatus =
        HomeActivityView.byTaskStatus(bySubject, activityTaskStatus);
    final filtered = byStatus
        .where((e) =>
            (activityFilter == 'all' || e['type'] == activityFilter) &&
            ('${e['title']} ${e['detail']}'
                .toLowerCase()
                .contains(activitySearch.trim().toLowerCase())))
        .toList();
    return _page([
      _hero('آخر نشاط', 'سجل زمني يجمع التقدم والتقييمات ومهام الدراسة.',
          Icons.history),
      SwitchListTile(
          title: const Text('عرض سجل النشاط'),
          value: show,
          onChanged: (v) =>
              _writeSettings({...preferences, 'showActivity': v})),
      if (show) ...[
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            decoration: const InputDecoration(
                labelText: 'بحث في سجل النشاط', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => activitySearch = v)),
        const SizedBox(height: 8),
        Wrap(spacing: 7, children: [
          for (final filter in const [
            ('all', 'الكل'),
            ('task', 'المهام'),
            ('lesson', 'الدروس'),
            ('assessment', 'التقييمات'),
            ('focus', 'جلسات التركيز'),
            ('action', 'سجل العمليات')
          ])
            ChoiceChip(
                label: Text(filter.$2),
                selected: activityFilter == filter.$1,
                onSelected: (_) => setState(() => activityFilter = filter.$1))
        ]),
        Wrap(spacing: 7, children: [
          for (final entry in const {
            'all': 'كل الفترات',
            'today': 'اليوم',
            'week': 'آخر 7 أيام',
            'month': 'آخر 30 يوماً'
          }.entries)
            ChoiceChip(
                label: Text(entry.value),
                selected: activityPeriod == entry.key,
                onSelected: (_) => setState(() {
                      activityPeriod = entry.key;
                      activityCustomRange = null;
                    }))
        ]),
        OutlinedButton.icon(
            onPressed: () async {
              final chosen = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  initialDateRange: activityCustomRange);
              if (chosen != null && mounted) {
                setState(() => activityCustomRange = chosen);
              }
            },
            icon: const Icon(Icons.date_range_outlined),
            label: Text(activityCustomRange == null
                ? 'فترة مخصصة'
                : 'من ${HomeActivityInsights.day(activityCustomRange!.start)} إلى ${HomeActivityInsights.day(activityCustomRange!.end)}')),
        Builder(builder: (_) {
          final subjectNames = <String>{
            for (final e in visible)
              if (HomeActivityView.subjectOf(e, plan: plan, nodes: nodes)
                  case final String name)
                name
          }.toList()
            ..sort();
          if (subjectNames.isEmpty) return const SizedBox.shrink();
          final current =
              subjectNames.contains(activitySubject) ? activitySubject : 'all';
          return AcademySelectField<String>(
              label: 'مادة النشاط',
              icon: Icons.history_edu_outlined,
              value: current,
              options: {
                'all': 'كل المواد',
                for (final name in subjectNames) name: name
              },
              onChanged: (v) => setState(() => activitySubject = v ?? 'all'));
        }),
        Wrap(spacing: 7, children: [
          for (final entry in const {
            'all': 'كل الحالات',
            'completed': 'مكتملة',
            'open': 'مفتوحة'
          }.entries)
            ChoiceChip(
                label: Text(entry.value),
                selected: activityTaskStatus == entry.key,
                onSelected: (_) =>
                    setState(() => activityTaskStatus = entry.key))
        ]),
        Builder(builder: (_) {
          final counts = HomeActivityView.countByType(bySubject);
          return Wrap(spacing: 7, children: [
            for (final entry in const {
              'task': 'المهام',
              'lesson': 'الدروس',
              'assessment': 'التقييمات',
              'focus': 'جلسات التركيز',
              'action': 'سجل العمليات'
            }.entries)
              if ((counts[entry.key] ?? 0) > 0)
                ActionChip(
                    label: Text('${entry.value}: ${counts[entry.key]}'),
                    onPressed: () => setState(() => activityFilter = entry.key))
          ]);
        }),
        SwitchListTile(
            title: const Text('إخفاء تفاصيل التقييمات'),
            value: hideAssessments,
            onChanged: (v) =>
                _writeSettings({...preferences, 'hideAssessmentDetails': v})),
        _heading('الوقت الفعلي مقابل المخطط اليوم'),
        HorizonBarChart(items: [
          HorizonBarItem(
              label: 'وقت المؤقت الفعلي (ثانية)',
              value: HomeActivityView.focusSecondsOn(
                  focusHistory, DateTime.now())),
          HorizonBarItem(
              label: 'الوقت المخطط (ثانية)',
              value:
                  HomeHub.dailyStats(plan, DateTime.now())['plannedSeconds'] ??
                      0),
        ]),
        _heading('ملخص سجل النشاط المصفّى'),
        Builder(builder: (_) {
          final days = HomeActivityExport.perDay(filtered);
          final types = HomeActivityExport.counts(filtered);
          final sortedDays = days.keys.toList()..sort((a, b) => b.compareTo(a));
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'الأحداث المطابقة: ${filtered.length} • أيام النشاط: ${days.length} • أنواع النشاط: ${types.length}'),
                if (sortedDays.isNotEmpty)
                  Text(
                      'أحدث يوم نشاط: ${sortedDays.first} (${days[sortedDays.first]} أحداث)'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: filtered.isEmpty
                      ? null
                      : () async {
                          try {
                            final bytes = Uint8List.fromList(
                                utf8.encode(HomeActivityExport.csv(filtered)));
                            final path = await FilePicker.platform.saveFile(
                                dialogTitle: 'تصدير سجل النشاط المصفّى',
                                fileName: 'student_activity.csv',
                                type: FileType.custom,
                                allowedExtensions: ['csv'],
                                bytes: bytes);
                            if (mounted) {
                              _message(path == null
                                  ? 'أُلغي تصدير سجل النشاط'
                                  : 'تم طلب حفظ سجل النشاط: $path');
                            }
                          } catch (error) {
                            if (mounted) {
                              _message(
                                  'تعذر تصدير سجل النشاط: ${describeError(error)}');
                            }
                          }
                        },
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('تصدير النتائج الظاهرة CSV'),
                ),
                const Text(
                    'يشمل التصدير نتائج البحث والفلاتر وإخفاء تفاصيل التقييمات، وليس السجل الأصلي غير المصفّى.'),
              ]);
        }),
        _heading('تحليلات الاستمرارية وجودة السجل'),
        Builder(builder: (_) {
          // Insights use the same privacy-masked records as the visible timeline.
          final today = DateTime.now();
          final start = DateTime(today.year, today.month, today.day - 7);
          final end = DateTime(today.year, today.month, today.day + 1);
          final comparison = HomeActivityInsights.compare(
              HomeActivityView.privacy(chronological,
                  hideAssessments: hideAssessments),
              start: start,
              end: end);
          final quality = HomeActivityInsights.quality(filtered);
          final weekly = HomeActivityInsights.byWeek(filtered);
          final weeks = weekly.keys.toList()..sort((a, b) => b.compareTo(a));
          final streak = HomeActivityInsights.streak(
              HomeActivityView.privacy(chronological,
                  hideAssessments: hideAssessments),
              today);
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HorizonFlow(spacing: 8, runSpacing: 6, children: [
                  HorizonInfoChip(label: Text('أيام نشاط متتابعة: $streak')),
                  HorizonInfoChip(
                      label:
                          Text('أحداث آخر 8 أيام: ${comparison['current']}')),
                  HorizonInfoChip(
                      label: Text('الفترة السابقة: ${comparison['previous']}')),
                  HorizonInfoChip(
                      label: Text('الفرق: ${comparison['difference']}')),
                ]),
                const Text(
                    'الأرقام تمثل أحداثاً مسجلة فقط، وليست إثباتاً للحضور أو إتقان الدروس.'),
                const SizedBox(height: 8),
                Text(
                    'جودة النتائج المصفّاة: تواريخ غير صالحة ${quality['invalidTimestamp']} •'
                    ' معرّف مصدر غير متاح ${quality['missingSourceId']} •'
                    ' وقت ممارسة غير موثق ${quality['missingPracticeAt']} •'
                    ' تواريخ مستقبلية ${quality['futureTimestamp']}'),
                if (weeks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('خط زمني أسبوعي (بداية الأسبوع يوم الاثنين)'),
                  ...weeks.take(8).map(
                      (week) => Text('الأسبوع $week: ${weekly[week]} أحداث')),
                ],
                const SizedBox(height: 8),
                const Text('التقرير الشهري (حسب الأشهر التقويمية المحلية)'),
                ...(() {
                  final months = HomeActivityInsights.byMonth(filtered);
                  final keys = months.keys.toList()
                    ..sort((a, b) => b.compareTo(a));
                  return keys
                      .take(12)
                      .map((month) => Text('$month: ${months[month]} أحداث'));
                })(),
                const SizedBox(height: 8),
                const Text(
                    'فترات الانقطاع بين أيام النشاط المسجلة (لا تعني غياباً مثبتاً)'),
                ...(() {
                  final gaps = HomeActivityInsights.gaps(filtered, limit: 8);
                  return gaps.isEmpty
                      ? <Widget>[
                          const HorizonInlineEmpty(
                              'لا توجد فجوات بين أيام النشاط المسجلة في النتائج الحالية.')
                        ]
                      : gaps
                          .map((gap) => Text(
                              'من ${gap['from']} إلى ${gap['through']}: ${gap['days']} أيام'))
                          .toList();
                })(),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: filtered.isEmpty
                      ? null
                      : () async {
                          try {
                            final bytes = Uint8List.fromList(utf8.encode(
                                HomeActivityInsights.monthlyCsv(filtered)));
                            final path = await FilePicker.platform.saveFile(
                                dialogTitle: 'تقرير النشاط الشهري',
                                fileName: 'student_activity_monthly.csv',
                                type: FileType.custom,
                                allowedExtensions: ['csv'],
                                bytes: bytes);
                            if (mounted) {
                              _message(path == null
                                  ? 'أُلغي التصدير'
                                  : 'تم طلب حفظ التقرير الشهري: $path');
                            }
                          } catch (error) {
                            if (mounted) {
                              _message(
                                  'تعذر تصدير التقرير الشهري: ${describeError(error)}');
                            }
                          }
                        },
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: const Text('تصدير التقرير الشهري CSV'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: filtered.isEmpty
                      ? null
                      : () async {
                          try {
                            final bytes = Uint8List.fromList(utf8.encode(
                                HomeActivityInsights.reportCsv(filtered)));
                            final path = await FilePicker.platform.saveFile(
                                dialogTitle: 'تقرير نشاط الطالب',
                                fileName: 'student_activity_report.csv',
                                type: FileType.custom,
                                allowedExtensions: ['csv'],
                                bytes: bytes);
                            if (mounted) {
                              _message(path == null
                                  ? 'أُلغي تصدير التقرير'
                                  : 'تم طلب حفظ التقرير: $path');
                            }
                          } catch (error) {
                            if (mounted) {
                              _message(
                                  'تعذر تصدير التقرير: ${describeError(error)}');
                            }
                          }
                        },
                  icon: const Icon(Icons.analytics_outlined),
                  label: const Text('تصدير التقرير التحليلي CSV'),
                ),
              ]);
        }),
        _heading('أحدث الأحداث (${filtered.length})'),
        if (events.isEmpty)
          const _EmptyBlock(
              'لا توجد أحداث مؤرخة محفوظة. ستظهر الأنشطة بعد تسجيلها.'),
        if (filtered.length > 120)
          Text(
              'يعرض أحدث 120 حدثاً من ${filtered.length}؛ ضيّق البحث أو التصفية لعرض البقية.'),
        ...filtered.take(120).map((event) => HorizonListRow(
            leading: Icon(switch (event['type']) {
              'assessment' => Icons.quiz_outlined,
              'focus' => Icons.timer_outlined,
              'lesson' => Icons.school_outlined,
              _ => Icons.check_circle_outline,
            }),
            title: Text(event['title'].toString()),
            subtitle: Text(
                '${event['detail']}\nوقت التسجيل: ${HomeHub.localTimestamp(event['timestamp'])}'
                '${event['practiceAt'] == null ? ' • وقت الممارسة الفعلي غير موثق' : ' • وقت الممارسة: ${HomeHub.localTimestamp(event['practiceAt'])} (${HomeHub.recordingGap(event) ?? ''})'}'
                '${event['deviceLabel'] == null ? '' : '\n${event['deviceLabel']}'}',
                maxLines: 4),
            isThreeLine: true,
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (event['type'] == 'action' &&
                  event['eventId'] != null &&
                  (event['kind'] == 'completed' ||
                      event['kind'] == 'reopened' ||
                      event['kind'] == 'rescheduled' ||
                      event['kind'] == 'edited'))
                TextButton(
                    onPressed: saving
                        ? null
                        : () => _undoActivity(event['eventId'].toString()),
                    child: const Text('تراجع')),
              TextButton(
                  onPressed: () => _openActivitySource(event),
                  child: const Text('المصدر')),
            ]))),
      ],
      const Text(
          'الأحداث مرتبطة بالطوابع الزمنية المحفوظة؛ لا يمكن استرجاع وقت إنجاز قديم لم يُسجل.'),
    ]);
  }

  /// Accepts a suggested lesson into today's plan; the saved plan is journaled as usual.
  Future<void> _acceptRecommendation(Map<String, dynamic> row) async {
    try {
      await _writePlan(HomeRecommendationActions.acceptLesson(plan,
          row: row, now: DateTime.now()));
      await _recordRecommendationDecision(row, 'accepted');
    } catch (e) {
      _message(e is FormatException
          ? e.message
          : 'تعذر قبول الاقتراح: ${describeError(e)}');
    }
  }

  /// Preview available slots before accepting a lesson. Nothing is saved until confirmation.
  Future<void> _scheduleRecommendation(Map<String, dynamic> row) async {
    final rawSeconds = row['durationSeconds'];
    final rawMinutes = row['minutes'];
    final seconds = rawSeconds is int && rawSeconds > 0
        ? rawSeconds.clamp(300, 7200).toInt()
        : (rawMinutes is int ? rawMinutes.clamp(5, 120).toInt() : 25) * 60;
    final options = HomeRecommendationSlots.suggest(
        tasks: plan,
        now: DateTime.now(),
        durationSeconds: seconds,
        calendarEvents: academicEvents,
        dailyCapacityMinutes: preferences['dailyGoalMinutes'] as int?,
        openingHour: preferences['recommendationOpeningHour'] as int? ?? 8,
        closingHour: preferences['recommendationClosingHour'] as int? ?? 21,
        blockedWeekdays: (preferences['recommendationRestDays'] as List?)
                ?.whereType<int>()
                .toSet() ??
            const <int>{},
        weekdayWindows: preferences['recommendationWeekdayWindows'],
        dateExceptions: preferences['recommendationDateExceptions']);
    if (!mounted) return;
    if (options.isEmpty) {
      _message(
          'لا توجد فترة متاحة خلال الأيام السبعة القادمة بين 08:00 و21:00.');
      return;
    }
    final chosen = await showModalBottomSheet<DateTime>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
                child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                  const ListTile(
                      title: Text('مواعيد مقترحة دون تعارض'),
                      subtitle: Text(
                          'تراعي المواعيد الأكاديمية المتكررة والسعة اليومية؛ لا تُغيّر أي مهمة قبل التأكيد. المهام بلا ساعة لا تحجز فترة تلقائياً.')),
                  for (final date in options)
                    ListTile(
                        leading: const Icon(Icons.event_available_outlined),
                        title: Text(
                            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}'),
                        onTap: () => Navigator.of(ctx).pop(date)),
                ])));
    if (chosen == null || !mounted) return;
    try {
      if (!HomeRecommendationSlots.isAvailable(
          at: chosen,
          now: DateTime.now(),
          durationSeconds: seconds,
          tasks: plan,
          calendarEvents: academicEvents,
          dailyCapacityMinutes: preferences['dailyGoalMinutes'] as int?,
          openingHour: preferences['recommendationOpeningHour'] as int? ?? 8,
          closingHour: preferences['recommendationClosingHour'] as int? ?? 21,
          blockedWeekdays: (preferences['recommendationRestDays'] as List?)
                  ?.whereType<int>()
                  .toSet() ??
              const <int>{},
          weekdayWindows: preferences['recommendationWeekdayWindows'],
          dateExceptions: preferences['recommendationDateExceptions'])) {
        throw const FormatException(
            'لم يعد الموعد متاحاً أو تجاوز السعة اليومية؛ اختر موعداً آخر');
      }
      await _writePlan(HomeRecommendationActions.acceptLesson(plan,
          row: row, now: DateTime.now(), scheduledAt: chosen));
      await _recordRecommendationDecision(row, 'scheduled',
          reason: chosen.toIso8601String());
    } catch (e) {
      _message('تعذر جدولة التوصية: ${describeError(e)}');
    }
  }

  /// Hides a suggestion for [days] days. Only the suggestion is hidden; the task or lesson is not changed.
  Future<void> _dismissRecommendation(
      Map<String, dynamic> row, int days) async {
    try {
      await _writeSettings({
        ...preferences,
        'recommendationDismissals': HomeRecommendationControls.dismiss(
            preferences['recommendationDismissals'], row, DateTime.now(),
            days: days)
      });
      await _recordRecommendationDecision(row, 'dismissed',
          reason: '$days days');
      _message(
          'كُتم "${row['title']}" لمدة $days يوماً. لم يتغير الدرس ولا المهمة.');
    } catch (e) {
      _message('تعذر كتم الاقتراح: ${describeError(e)}');
    }
  }

  Future<void> _recordRecommendationDecision(
      Map<String, dynamic> row, String action,
      {String reason = ''}) async {
    await _writeSettings({
      ...preferences,
      'recommendationDecisionLog': RecommendationDecisionLog.append(
          preferences['recommendationDecisionLog'],
          action: action,
          key: HomeRecommendationControls.key(row),
          at: DateTime.now(),
          reason: reason)
    });
  }

  /// Lists the accepted suggestions behind the quality counts.
  void _showAcceptedRecords() {
    var period = 'all';
    var status = 'all';
    horizonShowBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => StatefulBuilder(builder: (ctx, update) {
              final records = HomeRecommendationActions.acceptedInPeriod(
                  plan, period, DateTime.now(),
                  status: status);
              return SafeArea(
                  child: HorizonListView.children(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      children: [
                    const HorizonSectionHeader(
                        title: 'الاقتراحات المقبولة',
                        icon: Icons.fact_check_outlined,
                        subtitle:
                            'المهام التي أُضيفت من الاقتراحات، وحالة كل منها'),
                    Wrap(spacing: 6, children: [
                      for (final e in const {
                        'all': 'كل الفترات',
                        'today': 'اليوم',
                        'week': 'آخر 7 أيام',
                        'month': 'آخر 30 يوماً'
                      }.entries)
                        ChoiceChip(
                            label: Text(e.value),
                            selected: period == e.key,
                            onSelected: (_) => update(() => period = e.key))
                    ]),
                    Wrap(spacing: 6, children: [
                      for (final e
                          in HomeRecommendationActions.acceptedStatuses.entries)
                        ChoiceChip(
                            label: Text(e.value),
                            selected: status == e.key,
                            onSelected: (_) => update(() => status = e.key))
                    ]),
                    if (records.isEmpty)
                      const HorizonEmptyState(
                          icon: Icons.inbox_outlined,
                          title: 'لا اقتراحات مقبولة في هذه الفترة'),
                    for (final r in records)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: HorizonListRow(
                              leading: Icon(r['done'] == true
                                  ? Icons.check_circle_outline
                                  : Icons.radio_button_unchecked),
                              title: Text(r['title']?.toString() ?? 'مهمة'),
                              subtitle: Text(
                                  '${r['date']} • ${StudyDuration.label(StudyDuration.seconds(r))} • ${r['done'] == true ? 'مكتملة' : 'غير مكتملة'}'))),
                  ]));
            }));
  }

  Future<void> _addStudyInterval(int weekday) async {
    final start = await horizonShowTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 14, minute: 0));
    if (start == null || !mounted) return;
    final end = await horizonShowTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 16, minute: 0));
    if (end == null || !mounted) return;
    final a = start.hour * 60 + start.minute;
    final b = end.hour * 60 + end.minute;
    if (b <= a) {
      _message('يجب أن تنتهي الفترة بعد بدايتها');
      return;
    }
    final current = RecommendationStudyWindows.normalize(
        preferences['recommendationWeekdayWindows']);
    final old = current['$weekday'];
    final periods = old is Map && old['periods'] is List
        ? List<Map<String, dynamic>>.from((old['periods'] as List)
            .map((v) => Map<String, dynamic>.from(v as Map)))
        : <Map<String, dynamic>>[];
    // The first custom interval replaces the implicit default window.
    // Appending to that default would make nearly every first interval overlap.
    periods.add({'start': a, 'end': b});
    final proposed = {
      ...current,
      '$weekday': {'periods': periods}
    };
    final normalized = RecommendationStudyWindows.normalize(proposed);
    if (normalized['$weekday'] == null ||
        (normalized['$weekday']['periods'] as List).length != periods.length) {
      _message('الفترات متداخلة أو تجاوزت العدد المسموح (12 فترة)');
      return;
    }
    await _writeSettings(
        {...preferences, 'recommendationWeekdayWindows': normalized});
  }

  /// Edit all intervals for a particular date as one validated transaction.
  Future<void> _editStudyException([String? existingKey]) async {
    final now = DateTime.now();
    final day = existingKey == null
        ? await showDatePicker(
            context: context,
            initialDate: now,
            firstDate: DateTime(now.year - 1),
            lastDate: DateTime(now.year + 5))
        : DateTime.tryParse(existingKey);
    if (day == null || !mounted) return;
    final key =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final saved = RecommendationStudyWindows.normalizeExceptions(
        preferences['recommendationDateExceptions']);
    final previous = saved[key];
    var rest = previous == 'off';
    final periods = <Map<String, int>>[
      if (previous is Map && previous['periods'] is List)
        for (final p in previous['periods'] as List)
          if (p is Map && p['start'] is int && p['end'] is int)
            {'start': p['start'] as int, 'end': p['end'] as int},
    ];
    String clock(int minute) =>
        '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
    await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                  title: Text('استثناء الدراسة • $key'),
                  content: SizedBox(
                      width: 420,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        SwitchListTile(
                            title: const Text('إجازة كاملة'),
                            value: rest,
                            onChanged: (v) => refresh(() => rest = v)),
                        if (!rest) ...[
                          const Text(
                              'يمكن إضافة حتى 12 فترة؛ الفواصل بينها استراحات.'),
                          for (var i = 0; i < periods.length; i++)
                            ListTile(
                                key: ValueKey(
                                    '${periods[i]['start']}-${periods[i]['end']}'),
                                title: Text(
                                    '${clock(periods[i]['start']!)} – ${clock(periods[i]['end']!)}'),
                                trailing: IconButton(
                                    tooltip: 'حذف الفترة',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () =>
                                        refresh(() => periods.removeAt(i)))),
                          TextButton.icon(
                              icon: const Icon(Icons.add_circle_outline),
                              label: const Text('إضافة فترة دراسة'),
                              onPressed: () async {
                                if (periods.length >= 12) {
                                  _message('الحد الأقصى 12 فترة');
                                  return;
                                }
                                final start = await horizonShowTimePicker(
                                    context: ctx,
                                    initialTime:
                                        const TimeOfDay(hour: 9, minute: 0));
                                if (start == null || !ctx.mounted) return;
                                final end = await horizonShowTimePicker(
                                    context: ctx,
                                    initialTime:
                                        const TimeOfDay(hour: 11, minute: 0));
                                if (end == null || !ctx.mounted) return;
                                final candidate = {
                                  'start': start.hour * 60 + start.minute,
                                  'end': end.hour * 60 + end.minute
                                };
                                final valid = RecommendationStudyWindows
                                    .normalizeExceptions({
                                  key: {
                                    'periods': [...periods, candidate]
                                  }
                                });
                                if (!valid.containsKey(key) ||
                                    ((valid[key] as Map)['periods'] as List)
                                            .length !=
                                        periods.length + 1) {
                                  _message(
                                      'الفترة غير صحيحة أو تتداخل مع فترة أخرى');
                                  return;
                                }
                                refresh(() => periods.add(candidate));
                              }),
                        ],
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () async {
                          if (!rest && periods.isEmpty) {
                            _message(
                                'أضف فترة واحدة على الأقل أو اختر إجازة كاملة');
                            return;
                          }
                          final updated = {
                            ...saved,
                            key: rest ? 'off' : {'periods': periods}
                          };
                          final checked =
                              RecommendationStudyWindows.normalizeExceptions(
                                  updated);
                          if (!checked.containsKey(key) ||
                              (!rest &&
                                  ((checked[key] as Map)['periods'] as List)
                                          .length !=
                                      periods.length)) {
                            _message('تعذر حفظ فترات متداخلة أو غير صحيحة');
                            return;
                          }
                          try {
                            await _writeSettings({
                              ...preferences,
                              'recommendationDateExceptions': checked
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (e) {
                            _message('تعذر حفظ الاستثناء: ${describeError(e)}');
                          }
                        },
                        child: const Text('حفظ الاستثناء')),
                  ],
                )));
  }

  /// Postponement is explicit, bounded and never edits the original lesson/task.
  Future<void> _postponeRecommendation(Map<String, dynamic> row) async {
    final now = DateTime.now();
    final selected = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأجيل التوصية'),
                content: const Text(
                    'اختر مدة التأجيل؛ ستختفي التوصية مؤقتاً مع تسجيل القرار. لن تتغير المهمة أو الدرس.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  for (final days in const [1, 3, 7, 14, 30])
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, days),
                        child: Text('$days ${days == 1 ? 'يوم' : 'أيام'}')),
                ]));
    if (selected == null || !mounted) return;
    try {
      final dismissals = HomeRecommendationControls.dismiss(
          preferences['recommendationDismissals'], row, now,
          days: selected);
      final log = RecommendationDecisionLog.append(
          preferences['recommendationDecisionLog'],
          action: 'postponed',
          key: HomeRecommendationControls.key(row),
          at: now,
          reason: 'postponed $selected days');
      // Both related preference records are committed together.
      await _writeSettings({
        ...preferences,
        'recommendationDismissals': dismissals,
        'recommendationDecisionLog': log
      });
      _message('تم تأجيل التوصية $selected أيام دون تعديل الدرس أو المهمة');
    } catch (e) {
      _message('تعذر تأجيل التوصية: ${describeError(e)}');
    }
  }

  Future<void> _exportRecommendationReport(bool monthly, String format) async {
    try {
      final rows = RecommendationOutcomes.periods(
          preferences['recommendationDecisionLog'], plan, DateTime.now(),
          monthly: monthly, count: monthly ? 12 : 12);
      Uint8List bytes;
      if (format == 'pdf') {
        final text = rows
            .map((r) =>
                '${r['start']} — ${r['end']}: قبول ${r['accepted']}، جدولة ${r['scheduled']}، كتم ${r['dismissed']}، تأجيل ${r['postponed']}، إنجاز ${r['completed']}، مفتوحة ${r['open']}')
            .join('\n');
        bytes = await KnowledgePdf.render([
          {
            'title':
                monthly ? 'تقرير التوصيات الشهري' : 'تقرير التوصيات الأسبوعي',
            'markdown':
                'بيانات وصفية مسجلة، لا تثبت تحسن التعلم بسبب التوصيات.\n$text',
            'sourceRef': '',
            'folder': 'التوصيات',
            'tags': <String>[]
          }
        ],
            arabicFont: (await rootBundle
                    .load('assets/fonts/NotoNaskhArabic-Regular.ttf'))
                .buffer
                .asUint8List(),
            latinFont:
                (await rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
                    .buffer
                    .asUint8List());
      } else {
        bytes =
            Uint8List.fromList(utf8.encode(RecommendationOutcomes.csv(rows)));
      }
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ تقرير التوصيات',
          fileName: 'recommendations_${monthly ? 'monthly' : 'weekly'}.$format',
          type: FileType.custom,
          allowedExtensions: [format],
          bytes: bytes);
      if (mounted) {
        _message(path == null ? 'تم إلغاء الحفظ' : 'تم طلب حفظ التقرير: $path');
      }
    } catch (e) {
      if (mounted) _message('تعذر تصدير التقرير: ${describeError(e)}');
    }
  }

  Widget _recommendations() {
    final now = DateTime.now();
    final ranked = HomeIntelligence.rank(
        tasks: plan,
        nodes: nodes,
        progress: progress,
        subjects: AssessmentInsights.bySubject(history),
        reviewLessons: LessonReviewRecommendations.fromHistory(
            history: history, links: contentLinks, nodes: nodes),
        now: now,
        weights: HomeRecommendationWeights.normalize(
            preferences['recommendationWeights']));
    final statusById = {for (final p in progress) p['id']?.toString() ?? '': p};
    final titleById = {
      for (final n in nodes)
        n['id']?.toString() ?? '': n['title']?.toString() ?? 'درس'
    };
    final unmetById = <String, List<String>>{};
    for (final node in nodes) {
      final unmet =
          ProgressTracking.unmetPrerequisites(node, nodes, statusById);
      if (unmet.isNotEmpty) {
        unmetById[node['id']?.toString() ?? ''] = [
          for (final id in unmet) titleById[id] ?? id
        ];
      }
    }
    final adapted = RecommendationOutcomes.adaptiveRank(ranked, plan);
    final visibleRanked = HomeRecommendationControls.visible(
        adapted, preferences['recommendationDismissals'], now);
    final filteredRanked = HomeRecommendationActions.filter(visibleRanked,
        type: recType,
        subject: recSubject == 'all' ? null : recSubject,
        priority: recPriority,
        plan: plan,
        nodes: nodes);
    final split =
        HomeRecommendationActions.splitBlocked(filteredRanked, unmetById);
    final rows = split['visible']!;
    final blocked = split['blocked']!;
    final goal = preferences['dailyGoalMinutes'] as int;
    final remaining =
        HomeRecommendationActions.remainingMinutes(plan, now, goal);
    return _page([
      _hero(
          'توصيات الدراسة القابلة للتفسير',
          'ماذا أدرس أولاً؟ ولماذا هذا الاختيار؟',
          Icons.psychology_alt_outlined),
      _heading('أولوياتك الحالية',
          subtitle:
              'الترتيب يعتمد على موعد المهمة وحالة الدرس ومؤشر التذكر الذاتي.'),
      ExpansionTile(
          title: const Text('أوقات الدراسة المفضلة وأيام الراحة'),
          subtitle: const Text(
              'تُحفظ التفضيلات محلياً وتُطبّق على اقتراحات الجدولة والتحقق قبل الحفظ.'),
          children: [
            ListTile(
                title: const Text('نافذة الدراسة اليومية'),
                trailing: AcademyDropdown<String>(
                    value: (preferences['recommendationOpeningHour'] == 6)
                        ? 'early'
                        : 'regular',
                    items: const [
                      DropdownMenuItem(
                          value: 'regular', child: Text('08:00–21:00')),
                      DropdownMenuItem(
                          value: 'early', child: Text('06:00–23:00'))
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        _writeSettings({
                          ...preferences,
                          'recommendationOpeningHour': v == 'early' ? 6 : 8,
                          'recommendationClosingHour': v == 'early' ? 23 : 21
                        });
                      }
                    })),
            const ListTile(
                title: Text('تخصيص نافذة كل يوم بالدقيقة'),
                subtitle: Text(
                    'اختر بداية ونهاية مختلفة لكل يوم؛ يمكن تعديل أيام الراحة بشكل مستقل.')),
            for (final day in const {
              1: 'الإثنين',
              2: 'الثلاثاء',
              3: 'الأربعاء',
              4: 'الخميس',
              5: 'الجمعة',
              6: 'السبت',
              7: 'الأحد'
            }.entries)
              Builder(builder: (_) {
                final window = RecommendationStudyWindows.window(
                    DateTime(2026, 11, 16 + day.key - 1),
                    preferences['recommendationWeekdayWindows'],
                    defaultOpeningHour:
                        preferences['recommendationOpeningHour'] as int? ?? 8,
                    defaultClosingHour:
                        preferences['recommendationClosingHour'] as int? ?? 21);
                String clock(int minutes) =>
                    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
                return ListTile(
                    title: Text(day.value),
                    subtitle:
                        Text('${clock(window.start)} – ${clock(window.end)}'),
                    trailing: const Icon(Icons.access_time_outlined),
                    onTap: () async {
                      final start = await horizonShowTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                              hour: window.start ~/ 60,
                              minute: window.start % 60));
                      if (start == null || !mounted) return;
                      final end = await horizonShowTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                              hour: window.end == 1440 ? 23 : window.end ~/ 60,
                              minute:
                                  window.end == 1440 ? 59 : window.end % 60));
                      if (end == null || !mounted) return;
                      final a = start.hour * 60 + start.minute;
                      final b = end.hour * 60 + end.minute;
                      if (b <= a) {
                        _message(
                            'وقت النهاية يجب أن يكون بعد البداية في اليوم نفسه');
                        return;
                      }
                      final updated = RecommendationStudyWindows.normalize(
                          preferences['recommendationWeekdayWindows']);
                      updated['${day.key}'] = {'start': a, 'end': b};
                      await _writeSettings({
                        ...preferences,
                        'recommendationWeekdayWindows': updated
                      });
                    });
              }),
            const ListTile(
                title: Text('فترات متعددة واستراحات'),
                subtitle: Text(
                    'أضف فترات منفصلة في اليوم؛ الفراغ بين الفترات استراحة لا تُجدول فيها توصيات.')),
            for (final day in const {
              1: 'الإثنين',
              2: 'الثلاثاء',
              3: 'الأربعاء',
              4: 'الخميس',
              5: 'الجمعة',
              6: 'السبت',
              7: 'الأحد'
            }.entries)
              ListTile(
                  title: Text('فترات ${day.value}'),
                  subtitle: Text(RecommendationStudyWindows.periods(
                          DateTime(2026, 11, 16 + day.key - 1),
                          preferences['recommendationWeekdayWindows'],
                          defaultOpeningHour:
                              preferences['recommendationOpeningHour']
                                      as int? ??
                                  8,
                          defaultClosingHour:
                              preferences['recommendationClosingHour']
                                      as int? ??
                                  21)
                      .map((p) =>
                          '${p['start']! ~/ 60}:${(p['start']! % 60).toString().padLeft(2, '0')}–${p['end']! ~/ 60}:${(p['end']! % 60).toString().padLeft(2, '0')}')
                      .join('، ')),
                  trailing: const Icon(Icons.add_circle_outline),
                  onTap: () => _addStudyInterval(day.key)),
            for (final day in const {
              1: 'الإثنين',
              2: 'الثلاثاء',
              3: 'الأربعاء',
              4: 'الخميس',
              5: 'الجمعة',
              6: 'السبت',
              7: 'الأحد'
            }.entries)
              for (final period in RecommendationStudyWindows.periods(
                  DateTime(2026, 11, 16 + day.key - 1),
                  preferences['recommendationWeekdayWindows'],
                  defaultOpeningHour:
                      preferences['recommendationOpeningHour'] as int? ?? 8,
                  defaultClosingHour:
                      preferences['recommendationClosingHour'] as int? ?? 21))
                ListTile(
                    dense: true,
                    title: Text(
                        'حذف فترة ${day.value}: ${period['start']! ~/ 60}:${(period['start']! % 60).toString().padLeft(2, '0')}–${period['end']! ~/ 60}:${(period['end']! % 60).toString().padLeft(2, '0')}'),
                    trailing: const Icon(Icons.remove_circle_outline),
                    onTap: () {
                      final current = RecommendationStudyWindows.normalize(
                          preferences['recommendationWeekdayWindows']);
                      final existing = RecommendationStudyWindows.periods(
                          DateTime(2026, 11, 16 + day.key - 1), current,
                          defaultOpeningHour:
                              preferences['recommendationOpeningHour']
                                      as int? ??
                                  8,
                          defaultClosingHour:
                              preferences['recommendationClosingHour']
                                      as int? ??
                                  21);
                      final next = existing
                          .where((v) =>
                              v['start'] != period['start'] ||
                              v['end'] != period['end'])
                          .toList();
                      if (next.isEmpty) {
                        final rest =
                            (preferences['recommendationRestDays'] as List?)
                                    ?.whereType<int>()
                                    .toSet() ??
                                <int>{};
                        rest.add(day.key);
                        _writeSettings({
                          ...preferences,
                          'recommendationRestDays': rest.toList(),
                          'recommendationWeekdayWindows': {...current}
                            ..remove('${day.key}')
                        });
                      } else {
                        _writeSettings({
                          ...preferences,
                          'recommendationWeekdayWindows': {
                            ...current,
                            '${day.key}': {'periods': next}
                          }
                        });
                      }
                    }),
            ListTile(
                title: const Text('استثناء بتاريخ محدد'),
                subtitle: const Text(
                    'إجازة أو حتى 12 فترة منفصلة في التاريخ نفسه مع استراحات'),
                trailing: const Icon(Icons.event_busy_outlined),
                onTap: () => _editStudyException()),
            for (final entry in RecommendationStudyWindows.normalizeExceptions(
                    preferences['recommendationDateExceptions'])
                .entries)
              ListTile(
                  title: Text(entry.key),
                  subtitle: Text(entry.value == 'off'
                      ? 'إجازة'
                      : 'أوقات مخصصة؛ اضغط للتحرير'),
                  onTap: () => _editStudyException(entry.key),
                  trailing: IconButton(
                      tooltip: 'حذف الاستثناء',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        final exceptions =
                            RecommendationStudyWindows.normalizeExceptions(
                                preferences['recommendationDateExceptions']);
                        exceptions.remove(entry.key);
                        _writeSettings({
                          ...preferences,
                          'recommendationDateExceptions': exceptions
                        });
                      })),
            TextButton.icon(
                onPressed: () => _writeSettings({
                      ...preferences,
                      'recommendationWeekdayWindows': <String, dynamic>{}
                    }),
                icon: const Icon(Icons.restore),
                label: const Text('استعادة نوافذ الأيام الافتراضية')),
            Wrap(spacing: 6, children: [
              for (final day in const {
                1: 'الإثنين',
                2: 'الثلاثاء',
                3: 'الأربعاء',
                4: 'الخميس',
                5: 'الجمعة',
                6: 'السبت',
                7: 'الأحد'
              }.entries)
                FilterChip(
                    label: Text(day.value),
                    selected: (preferences['recommendationRestDays'] as List?)
                            ?.contains(day.key) ==
                        true,
                    onSelected: (selected) {
                      final days =
                          (preferences['recommendationRestDays'] as List?)
                                  ?.whereType<int>()
                                  .toSet() ??
                              <int>{};
                      if (selected) {
                        days.add(day.key);
                      } else {
                        days.remove(day.key);
                      }
                      _writeSettings({
                        ...preferences,
                        'recommendationRestDays': days.toList()..sort()
                      });
                    })
            ]),
          ]),
      ExpansionTile(
          title: const Text('سجل قرارات التوصيات'),
          subtitle: const Text(
              'قبول وجدولة وتأجيل وكتم؛ آخر 250 قراراً محفوظاً محلياً.'),
          children: [
            for (final entry in RecommendationDecisionLog.normalize(
                    preferences['recommendationDecisionLog'])
                .reversed
                .take(30))
              ListTile(
                  title: Text('${entry['action']} • ${entry['key']}'),
                  subtitle: Text('${entry['at']} ${entry['reason']}'))
          ]),
      ExpansionTile(
          title: const Text('تقارير التوصيات وقياس الفعالية'),
          subtitle: const Text(
              'إحصاءات وصفية أسبوعية وشهرية، وتصدير CSV وPDF بالعربية؛ لا تُثبت السببية.'),
          children: [
            ListTile(
                title: const Text('معدل إنجاز التوصيات المقبولة'),
                subtitle: Text(
                    '${(RecommendationOutcomes.completionRatio(plan) * 100).toStringAsFixed(1)}% من مهام التوصيات المسجلة؛ ليس مقياساً للتحسن السببي.')),
            for (final row in RecommendationOutcomes.periods(
                preferences['recommendationDecisionLog'], plan, now, count: 4))
              ListTile(
                  title: Text('${row['start']} – ${row['end']}'),
                  subtitle: Text(
                      'قبول ${row['accepted']} • جدولة ${row['scheduled']} • كتم ${row['dismissed']} • تأجيل ${row['postponed']} • إنجاز ${row['completed']}')),
            HorizonFlow(spacing: 8, children: [
              TextButton(
                  onPressed: () => _exportRecommendationReport(false, 'csv'),
                  child: const Text('أسبوعي CSV')),
              TextButton(
                  onPressed: () => _exportRecommendationReport(true, 'csv'),
                  child: const Text('شهري CSV')),
              TextButton(
                  onPressed: () => _exportRecommendationReport(false, 'pdf'),
                  child: const Text('أسبوعي PDF')),
              TextButton(
                  onPressed: () => _exportRecommendationReport(true, 'pdf'),
                  child: const Text('شهري PDF')),
            ]),
          ]),
      Text('الوقت المتبقي من هدفك اليومي: $remaining دقيقة'),
      Builder(builder: (_) {
        final quality = HomeRecommendationActions.qualityStats(
            plan, preferences['recommendationDismissals']);
        return ListTile(
            leading: const Icon(Icons.insights_outlined),
            onTap: () => _showAcceptedRecords(),
            title: Text(
                'قبلتَ ${quality['accepted']} اقتراحاً، وأنجزتَ ${quality['completed']} منها'),
            subtitle: Text(
                'كتمتَ ${quality['dismissed']} اقتراحاً. هذه أرقام من سجلك، وليست حكماً على جودة التوصية. اضغط لعرض السجلات.'));
      }),
      ExpansionTile(
          title: const Text('أوزان قاعدة التوصية'),
          subtitle:
              const Text('ترفع المجموعة أو تخفضها؛ 100% هو الوضع الافتراضي.'),
          children: [
            for (final group in const {
              'task': 'المهام ومواعيدها',
              'review': 'المراجعة المرتبطة بالأسئلة',
              'progress': 'الدروس المبدوءة',
              'assessment': 'التذكر الذاتي للمواد'
            }.entries)
              ListTile(
                  title: Text(group.value),
                  trailing: SizedBox(
                      width: 160,
                      child: AcademySelectField<int>(
                          label: 'الوزن',
                          icon: Icons.tune,
                          value: HomeRecommendationWeights.normalize(
                              preferences['recommendationWeights'])[group.key],
                          options: {
                            for (final w in HomeRecommendationWeights.options)
                              w: '$w%'
                          },
                          onChanged: (v) {
                            if (v != null) {
                              _writeSettings({
                                ...preferences,
                                'recommendationWeights': {
                                  ...HomeRecommendationWeights.normalize(
                                      preferences['recommendationWeights']),
                                  group.key: v
                                }
                              });
                            }
                          }))),
          ]),
      Builder(builder: (_) {
        final quality = HomeRecommendationActions.qualityStats(
            plan, preferences['recommendationDismissals']);
        return InkWell(
            onTap: _showAcceptedRecords,
            child: HorizonBarChart(items: [
              HorizonBarItem(label: 'مقبولة', value: quality['accepted'] ?? 0),
              HorizonBarItem(
                  label: 'مكتملة منها', value: quality['completed'] ?? 0),
              HorizonBarItem(label: 'مكتومة', value: quality['dismissed'] ?? 0),
            ]));
      }),
      Wrap(spacing: 6, children: [
        for (final entry in const {
          'all': 'كل الأنواع',
          'lesson': 'دروس',
          'task': 'مهام',
          'assessment': 'مواد'
        }.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: recType == entry.key,
              onSelected: (_) => setState(() => recType = entry.key)),
        for (final entry in HomeRecommendationActions.priorities.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: recPriority == entry.key,
              onSelected: (_) => setState(() => recPriority = entry.key)),
      ]),
      Builder(builder: (_) {
        final names = <String>{
          for (final r in ranked)
            if (HomeRecommendationActions.subjectOf(r, plan: plan, nodes: nodes)
                case final String name)
              name
        }.toList()
          ..sort();
        if (names.isEmpty) return const SizedBox.shrink();
        final current = names.contains(recSubject) ? recSubject : 'all';
        return AcademySelectField<String>(
            label: 'مادة التوصية',
            icon: Icons.auto_awesome_outlined,
            value: current,
            options: {'all': 'كل المواد', for (final name in names) name: name},
            onChanged: (v) => setState(() => recSubject = v ?? 'all'));
      }),
      if (rows.isEmpty)
        const _EmptyBlock(
            'أضف خطة أو ابدأ درساً لتظهر توصيات ترتبط ببياناتك، أو راجع المخفية.'),
      for (var i = 0; i < rows.length; i++)
        HorizonListRow(
            leading: CircleAvatar(child: Text('${i + 1}')),
            title: Text(rows[i]['title']?.toString() ?? ''),
            subtitle: Text(
                '${rows[i]['reason']}\nمدة مقترحة: ${rows[i]['minutes']} دقيقة'
                '\nالدليل: ${HomeRecommendationActions.evidenceLabel(rows[i]['type']?.toString() ?? '')}'
                '${(rows[i]['minutes'] as int? ?? 0) > remaining ? '\nيتجاوز وقتك المتبقي اليوم' : ''}'),
            isThreeLine: true,
            trailing: Text('أولوية ${rows[i]['score']}'),
            onTap: () => _open(HomeFocusScreen(
                store: widget.store,
                suggestedTitle: rows[i]['title']?.toString(),
                suggestedTaskId: rows[i]['type'] == 'task'
                    ? rows[i]['id']?.toString()
                    : null))),
      if (rows.isNotEmpty)
        Wrap(spacing: 6, alignment: WrapAlignment.end, children: [
          for (final row in rows.take(8)) ...[
            if (row['type'] == 'lesson')
              TextButton(
                  onPressed: saving ? null : () => _scheduleRecommendation(row),
                  child: Text('جدولة: ${row['title']}',
                      overflow: TextOverflow.ellipsis)),
            if (row['type'] == 'lesson')
              TextButton(
                  onPressed: saving ? null : () => _acceptRecommendation(row),
                  child: Text('قبول: ${row['title']}',
                      overflow: TextOverflow.ellipsis)),
            TextButton(
                onPressed: () => _postponeRecommendation(row),
                child: const Text('تأجيل...')),
            TextButton(
                onPressed: () => _dismissRecommendation(row, 1),
                child: Text('كتم يوماً: ${row['title']}',
                    overflow: TextOverflow.ellipsis)),
            TextButton(
                onPressed: () => _dismissRecommendation(row, 7),
                child: Text('كتم 7 أيام: ${row['title']}',
                    overflow: TextOverflow.ellipsis)),
            TextButton(
                onPressed: () => _dismissRecommendation(row, 30),
                child: Text('رفض 30 يوماً: ${row['title']}',
                    overflow: TextOverflow.ellipsis)),
          ],
        ]),
      if (blocked.isNotEmpty)
        _heading('محجوبة بالمتطلبات السابقة (${blocked.length})'),
      for (final row in blocked.take(20))
        HorizonListRow(
            leading: const Icon(Icons.lock_outline),
            title: Text(row['title']?.toString() ?? ''),
            subtitle: Text(row['reason']?.toString() ?? '')),
      FilledButton.icon(
          onPressed: () => _open(HomeCoachScreen(store: widget.store)),
          icon: const Icon(Icons.smart_toy_outlined),
          label: const Text('إنشاء جلسات حسب الوقت المتاح')),
      const HorizonListRow(
          leading: Icon(Icons.info_outline),
          title: Text('اقتراحات بقواعد محلية وليست خدمة ذكاء اصطناعي توليدي.'),
          subtitle: Text(
              'لا تُغيّر المواعيد أو الدروس إلا عند قبولك الصريح لاقتراح.')),
    ]);
  }

  static const shortcutNames = <String, String>{
    'add_task': 'إضافة مهمة',
    'summary': 'إنشاء ملخص',
    'search': 'بحث في الأكاديمية',
    'open_lesson': 'فتح درس',
    'dashboard': 'لوحة الطالب',
    'learning': 'المسارات والدروس',
    'assessments': 'تحليل الاختبارات',
    'planner': 'التقويم والتذكيرات',
    'workspace': 'مركز العلوم والأعمال',
    'books': 'استوديو الكتب',
    'lectures': 'استوديو المحاضرات',
    'appearance': 'المظهر والألوان',
    'focus': 'مؤقت التركيز',
    'coach': 'المساعد الدراسي المحلي',
    'alerts': 'مركز التذكيرات',
    'layout': 'تصميم الرئيسية',
    'goals': 'أهدافي التعليمية',
    'resume': 'نقاط متابعة المحتوى',
    'day': 'يومي الدراسي الذكي',
    'doctor': 'فحص صحة البيانات',
  };

  Widget _shortcuts() {
    final selected = (preferences['shortcuts'] as List).cast<String>();
    return _page([
      _hero('اختصارات مخصصة', 'اختر الأدوات التي تستخدمها، ورتّب وصولك السريع.',
          Icons.tune_outlined),
      _heading('اختصاراتي (${selected.length})',
          subtitle:
              'اسحب مقبض الترتيب في بداية كل صف لتغيير الترتيب؛ التغيير يُحفظ على الجهاز.'),
      _heading('اقتراحات ذكية حسب الوقت والسياق',
          subtitle: 'اقتراحات محلية لا تُنفّذ أي إجراء تلقائيًا.'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final mode in HomeShortcutAutomation.contexts)
          ChoiceChip(
              label: Text(switch (mode) {
                'automatic' => 'تلقائي',
                'study' => 'دراسة',
                'exams' => 'اختبارات',
                _ => 'مهام عاجلة',
              }),
              selected: preferences['shortcutContext'] == mode,
              onSelected: (_) =>
                  _writeSettings({...preferences, 'shortcutContext': mode})),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final id in HomeShortcutAutomation.suggest(
            now: DateTime.now(),
            context:
                HomeShortcutAutomation.context(preferences['shortcutContext']),
            tasks: plan,
            known: HomeHub.shortcutIds.toSet()))
          ActionChip(
              label: Text(shortcutNames[id] ?? id),
              onPressed: () => _openShortcut(id)),
      ]),
      _heading('إحصاءات الاستخدام والخصوصية'),
      SwitchListTile(
          title: const Text('السماح بإحصاءات فتح الاختصارات'),
          subtitle: const Text('محلي فقط؛ معطل افتراضيًا، ولا يُرسل للخادم.'),
          value: preferences['shortcutTracking'] == true,
          onChanged: (v) =>
              _writeSettings({...preferences, 'shortcutTracking': v})),
      Text(
          'عدد عمليات الفتح المسجلة: ${HomeShortcutAdvanced.usage(preferences['shortcutUsage'], HomeHub.shortcutIds.toSet()).length}'),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(
            onPressed: () =>
                _writeSettings({...preferences, 'shortcutUsage': []}),
            icon: const Icon(Icons.delete_outline),
            label: const Text('حذف سجل الاستخدام')),
        for (final e in (HomeShortcutAdvanced.counts(
                    preferences['shortcutUsage'], HomeHub.shortcutIds.toSet())
                .entries
                .toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .take(5))
          Chip(label: Text('${shortcutNames[e.key] ?? e.key}: ${e.value}')),
      ]),
      _heading('قواعد الظهور حسب اليوم والساعة والسياق',
          subtitle: 'يمكن تعديل كل قاعدة أو حذفها.'),
      Wrap(spacing: 8, children: [
        FilledButton.tonalIcon(
            onPressed: _addShortcutRule,
            icon: const Icon(Icons.add_alarm),
            label: const Text('إضافة قاعدة')),
        for (final id in HomeShortcutAdvanced.active(
            raw: preferences['shortcutRules'],
            now: DateTime.now(),
            context:
                HomeShortcutAutomation.context(preferences['shortcutContext']),
            known: HomeHub.shortcutIds.toSet()))
          ActionChip(
              label: Text(shortcutNames[id] ?? id),
              onPressed: () => _openShortcut(id)),
      ]),
      for (final rule in HomeShortcutAdvanced.rules(
          preferences['shortcutRules'], HomeHub.shortcutIds.toSet()))
        ListTile(
            title: Text(shortcutNames[rule['id']] ?? '${rule['id']}'),
            subtitle: Text(
                'اليوم ${rule['weekday'] == 0 ? 'الكل' : rule['weekday']} • ${rule['from']}–${rule['to']} دقيقة • ${rule['context']}'),
            onTap: () => _addShortcutRule(existing: rule),
            trailing: IconButton(
                tooltip: 'حذف القاعدة',
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  final next = HomeShortcutAdvanced.rules(
                      preferences['shortcutRules'],
                      HomeHub.shortcutIds.toSet());
                  next.removeWhere((r) => jsonEncode(r) == jsonEncode(rule));
                  _writeSettings({...preferences, 'shortcutRules': next});
                })),
      _heading('اختصارات مركبة — التنفيذ بموافقة صريحة'),
      FilledButton.tonalIcon(
          onPressed: _addShortcutWorkflow,
          icon: const Icon(Icons.playlist_add),
          label: const Text('إنشاء سلسلة خطوات')),
      for (final entry in HomeShortcutAdvanced.workflows(
              preferences['shortcutWorkflows'], HomeHub.shortcutIds.toSet())
          .entries)
        ListTile(
            title: Text(entry.key),
            subtitle: Text(
                entry.value.map((id) => shortcutNames[id] ?? id).join(' ← ')),
            onTap: () => _runShortcutWorkflow(entry.key, entry.value),
            trailing: IconButton(
                tooltip: 'حذف سير العمل',
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  final next = HomeShortcutAdvanced.workflows(
                      preferences['shortcutWorkflows'],
                      HomeHub.shortcutIds.toSet());
                  next.remove(entry.key);
                  _writeSettings({...preferences, 'shortcutWorkflows': next});
                })),
      _heading('محرر العرض ومعاينة فورية'),
      Wrap(spacing: 8, children: [
        for (final mode in HomeShortcutAdvanced.layouts)
          ChoiceChip(
              label: Text(switch (mode) {
                'list' => 'قائمة',
                'grid2' => 'شبكة 2',
                _ => 'شبكة 3'
              }),
              selected: preferences['shortcutLayout'] == mode,
              onSelected: (_) =>
                  _writeSettings({...preferences, 'shortcutLayout': mode})),
        for (final size in HomeShortcutAdvanced.sizes)
          ChoiceChip(
              label: Text(switch (size) {
                'small' => 'صغير',
                'large' => 'كبير',
                _ => 'متوسط'
              }),
              selected: preferences['shortcutSize'] == size,
              onSelected: (_) =>
                  _writeSettings({...preferences, 'shortcutSize': size})),
      ]),
      _shortcutPreview(selected),
      _heading('كثافة عرض الاختصارات'),
      Wrap(spacing: 8, children: [
        for (final density in HomeShortcutAutomation.densities)
          ChoiceChip(
              label: Text(switch (density) {
                'comfortable' => 'مريح',
                'compact' => 'مكثف',
                _ => 'متوازن',
              }),
              selected: preferences['shortcutDensity'] == density,
              onSelected: (_) =>
                  _writeSettings({...preferences, 'shortcutDensity': density})),
      ]),
      SwitchListTile(
          title: const Text('عرض بطاقات الإحصاءات بشكل مختصر'),
          subtitle: const Text('يُطبّق على لوحة الرئيسية فقط'),
          value: preferences['compactCards'] == true,
          onChanged: (v) =>
              _writeSettings({...preferences, 'compactCards': v})),
      if (selected.isEmpty)
        const _EmptyBlock('لا توجد اختصارات مضافة. اختر بعض الأدوات أدناه.'),
      SizedBox(
          height: selected.length *
                  (preferences['shortcutDensity'] == 'compact'
                      ? 58.0
                      : preferences['shortcutDensity'] == 'comfortable'
                          ? 84.0
                          : 72.0) +
              8,
          child: HorizonReorderableListView.builder(
            buildDefaultDragHandles: false,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: selected.length,
            itemBuilder: (ctx, index) {
              final id = selected[index];
              final reason = HomeShortcutContext.unavailableReason(id,
                  hasSearch: widget.onSearch != null,
                  hasLessons: nodes.any((n) => n['level'] == 5));
              final count = HomeShortcutContext.countLabel(id,
                  plan: plan, focus: focusHistory, now: DateTime.now());
              final iconKey = styleMap()[id]?['icon'];
              return ListTile(
                key: ValueKey(id),
                leading: ReorderableDragStartListener(
                    index: index,
                    child: const Tooltip(
                        message: 'اسحب لإعادة الترتيب',
                        child: Icon(Icons.drag_indicator))),
                title: Row(children: [
                  Icon(_shortcutIcon(iconKey), size: 20),
                  const SizedBox(width: 8),
                  Flexible(
                      child: Text(
                          HomeShortcutStyles.displayName(
                              id, styleMap(), shortcutNames[id] ?? id),
                          overflow: TextOverflow.ellipsis)),
                ]),
                subtitle: Text([
                  'اللون: ${styleMap()[id]?['color'] ?? 'افتراضي'}',
                  if (count != null) count,
                  if (reason != null) reason,
                ].join('\n')),
                enabled: reason == null,
                onTap: reason == null ? () => _openShortcut(id) : null,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      tooltip: 'تعديل الاسم واللون',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _editShortcutStyle(id)),
                  IconButton(
                      tooltip: 'إزالة',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _writeSettings({
                            ...preferences,
                            'shortcuts': [...selected]..remove(id)
                          })),
                ]),
              );
            },
            onReorder: (oldIndex, newIndex) {
              if (newIndex > oldIndex) newIndex--;
              final next = [...selected];
              final item = next.removeAt(oldIndex);
              next.insert(newIndex, item);
              _writeSettings({...preferences, 'shortcuts': next});
            },
          )),
      _heading('ملفات الاختصارات المحفوظة',
          subtitle:
              'احفظ مجموعات عمل مستقلة واستعد ترتيبها وأسماءها وألوانها.'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
            onPressed: _exportShortcutData,
            icon: const Icon(Icons.upload_file),
            label: const Text('نسخ ملف JSON')),
        OutlinedButton.icon(
            onPressed: _importShortcutData,
            icon: const Icon(Icons.download),
            label: const Text('استيراد JSON')),
        OutlinedButton.icon(
            onPressed: _saveShortcutBackup,
            icon: const Icon(Icons.save_alt),
            label: const Text('حفظ نسخة ملف')),
        OutlinedButton.icon(
            onPressed: _restoreShortcutBackup,
            icon: const Icon(Icons.folder_open),
            label: const Text('استعادة من ملف')),
        FilledButton.icon(
            onPressed: _saveShortcutProfile,
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ ملف جديد')),
        for (final entry in HomeShortcutProfiles.normalize(
                preferences['shortcutProfiles'], HomeHub.shortcutIds.toSet())
            .entries)
          InputChip(
              label: Text(entry.key),
              onPressed: () => _applyShortcutProfile(entry.value),
              onDeleted: () => _deleteShortcutProfile(entry.key),
              deleteButtonTooltipMessage: 'حذف الملف المحفوظ'),
      ]),
      _heading('مجموعات جاهزة',
          subtitle:
              'اختر مجموعة للدراسة أو التخطيط أو التحليل دون تغيير بيانات الأدوات.'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final entry in HomeShortcutProfiles.presets.entries)
          ActionChip(
              label: Text(switch (entry.key) {
                'study' => 'الدراسة',
                'planning' => 'التخطيط',
                _ => 'التحليل',
              }),
              onPressed: () =>
                  _writeSettings({...preferences, 'shortcuts': entry.value})),
      ]),
      _heading('تحكم شامل بتخطيط الرئيسية'),
      FilledButton.icon(
          onPressed: () => _open(HomeLayoutEditorScreen(store: widget.store)),
          icon: const Icon(Icons.dashboard_customize_outlined),
          label: const Text('ترتيب البطاقات والألوان والقوالب')),
      _heading('إضافة اختصار'),
      for (final id
          in HomeHub.shortcutIds.where((id) => !selected.contains(id)))
        HorizonListRow(
            leading: const Icon(Icons.add_circle_outline),
            title: Text(shortcutNames[id] ?? id),
            onTap: () => _writeSettings({
                  ...preferences,
                  'shortcuts': [...selected, id]
                })),
      OutlinedButton.icon(
          onPressed: () => _writeSettings(
              {...preferences, 'shortcuts': HomeHub.defaultShortcuts}),
          icon: const Icon(Icons.restore),
          label: const Text('استعادة الاختصارات الافتراضية')),
      const Text(
          'تُظهر هذه الشاشة اختصارات فعالة إلى أدوات موجودة، ولا تُنشئ نسخاً مكررة من البيانات.'),
    ]);
  }

  Widget _shortcutPreview(List<String> selected) {
    final mode = HomeShortcutAdvanced.layout(preferences['shortcutLayout']);
    final size = HomeShortcutAdvanced.size(preferences['shortcutSize']);
    final height = size == 'small'
        ? 56.0
        : size == 'large'
            ? 104.0
            : 76.0;
    final ids = selected;
    if (ids.isEmpty) return const SizedBox.shrink();
    if (mode == 'list') {
      return Column(children: [
        for (final id in ids)
          SizedBox(
              height: height,
              child: Card(child: Center(child: Text(shortcutNames[id] ?? id))))
      ]);
    }
    return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: ids.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: mode == 'grid3' ? 3 : 2,
            mainAxisExtent: height < 88 ? 100 : height + 16),
        itemBuilder: (_, i) {
          final id = ids[i];
          return DragTarget<String>(
            onWillAcceptWithDetails: (details) =>
                details.data != id && ids.contains(details.data),
            onAcceptWithDetails: (details) {
              final reordered =
                  HomeShortcutOrder.move(selected, details.data, id);
              if (!listEquals(reordered, selected)) {
                _writeSettings({...preferences, 'shortcuts': reordered});
              }
            },
            builder: (ctx, candidates, rejected) => LongPressDraggable<String>(
              data: id,
              feedback: Material(
                  elevation: 8,
                  child: SizedBox(
                      width: 145,
                      child: Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(shortcutNames[id] ?? id))))),
              childWhenDragging:
                  const Card(child: Center(child: Icon(Icons.drag_indicator))),
              child: Card(
                  color: candidates.isNotEmpty
                      ? Theme.of(ctx).colorScheme.primaryContainer
                      : null,
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                            child: Text(shortcutNames[id] ?? id,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis)),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                  tooltip: 'تحريك لليمين أو للأعلى',
                                  icon: const Icon(Icons.arrow_back, size: 18),
                                  constraints: const BoxConstraints(
                                      minWidth: 32, minHeight: 32),
                                  padding: EdgeInsets.zero,
                                  onPressed: i == 0
                                      ? null
                                      : () => _writeSettings({
                                            ...preferences,
                                            'shortcuts':
                                                HomeShortcutOrder.shift(
                                                    selected, id, -1)
                                          })),
                              IconButton(
                                  tooltip: 'تحريك لليسار أو للأسفل',
                                  icon:
                                      const Icon(Icons.arrow_forward, size: 18),
                                  constraints: const BoxConstraints(
                                      minWidth: 32, minHeight: 32),
                                  padding: EdgeInsets.zero,
                                  onPressed: i == ids.length - 1
                                      ? null
                                      : () => _writeSettings({
                                            ...preferences,
                                            'shortcuts':
                                                HomeShortcutOrder.shift(
                                                    selected, id, 1)
                                          })),
                            ]),
                      ])),
            ),
          );
        });
  }

  Future<void> _addShortcutRule({Map<String, dynamic>? existing}) async {
    String id = existing?['id'] as String? ?? HomeHub.shortcutIds.first;
    int weekday = existing?['weekday'] as int? ?? 0;
    final initialFrom = existing?['from'] as int? ?? 480;
    final initialTo = existing?['to'] as int? ?? 1260;
    TimeOfDay start =
        TimeOfDay(hour: initialFrom ~/ 60, minute: initialFrom % 60);
    TimeOfDay end =
        TimeOfDay(hour: (initialTo ~/ 60) % 24, minute: initialTo % 60);
    String mode = existing?['context'] as String? ?? 'any';
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: Text(existing == null
                        ? 'قاعدة ظهور اختصار'
                        : 'تعديل قاعدة الظهور'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      AcademyDropdown<String>(
                          value: id,
                          isExpanded: true,
                          items: [
                            for (final x in HomeHub.shortcutIds)
                              DropdownMenuItem(
                                  value: x, child: Text(shortcutNames[x] ?? x))
                          ],
                          onChanged: (v) {
                            if (v != null) update(() => id = v);
                          }),
                      AcademyDropdown<int>(
                          value: weekday,
                          isExpanded: true,
                          items: [
                            for (var d = 0; d <= 7; d++)
                              DropdownMenuItem(
                                  value: d,
                                  child: Text(
                                      d == 0 ? 'كل الأيام' : 'يوم الأسبوع $d'))
                          ],
                          onChanged: (v) {
                            if (v != null) update(() => weekday = v);
                          }),
                      AcademyDropdown<String>(
                          value: mode,
                          isExpanded: true,
                          items: [
                            for (final m in [
                              'any',
                              'study',
                              'exams',
                              'urgent',
                              'automatic'
                            ])
                              DropdownMenuItem(value: m, child: Text(m))
                          ],
                          onChanged: (v) {
                            if (v != null) update(() => mode = v);
                          }),
                      ListTile(
                          title: const Text('البداية'),
                          subtitle: Text(start.format(ctx)),
                          onTap: () async {
                            final t = await showTimePicker(
                                context: ctx, initialTime: start);
                            if (t != null) update(() => start = t);
                          }),
                      ListTile(
                          title: const Text('النهاية'),
                          subtitle: Text(end.format(ctx)),
                          onTap: () async {
                            final t = await showTimePicker(
                                context: ctx, initialTime: end);
                            if (t != null) update(() => end = t);
                          }),
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('إضافة'))
                    ])));
    if (confirmed != true || !mounted) return;
    final from = start.hour * 60 + start.minute;
    final to = end.hour * 60 + end.minute;
    if (from >= to) {
      _message('وقت النهاية يجب أن يكون بعد البداية');
      return;
    }
    final current = HomeShortcutAdvanced.rules(
        preferences['shortcutRules'], HomeHub.shortcutIds.toSet());
    if (existing != null) {
      current.removeWhere((r) => jsonEncode(r) == jsonEncode(existing));
    }
    if (current.length >= 40) {
      _message('الحد الأقصى 40 قاعدة');
      return;
    }
    await _writeSettings({
      ...preferences,
      'shortcutRules': [
        ...current,
        {'id': id, 'weekday': weekday, 'from': from, 'to': to, 'context': mode}
      ]
    });
  }

  Future<void> _addShortcutWorkflow() async {
    final name = TextEditingController();
    final selected = <String>[];
    final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [name],
            child: StatefulBuilder(
                builder: (ctx, update) => AlertDialog(
                        title: const Text('سلسلة اختصارات آمنة'),
                        content: SizedBox(
                            width: 420,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: name,
                                      maxLength: 32,
                                      decoration: const InputDecoration(
                                          labelText: 'اسم السلسلة')),
                                  Text(
                                      'الخطوات: ${selected.map((id) => shortcutNames[id] ?? id).join(' ← ')}'),
                                  for (final id in HomeHub.shortcutIds)
                                    ListTile(
                                        dense: true,
                                        title: Text(shortcutNames[id] ?? id),
                                        trailing: const Icon(Icons.add),
                                        onTap: selected.length >= 6
                                            ? null
                                            : () =>
                                                update(() => selected.add(id))),
                                  TextButton(
                                      onPressed: () => update(() {
                                            if (selected.isNotEmpty) {
                                              selected.removeLast();
                                            }
                                          }),
                                      child: const Text('حذف آخر خطوة')),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حفظ'))
                        ]))));
    final label = name.text.trim();
    name.dispose();
    if (result != true || !mounted) return;
    if (label.isEmpty || selected.isEmpty) {
      _message('حدد اسمًا وخطوة واحدة على الأقل');
      return;
    }
    final next = HomeShortcutAdvanced.workflows(
        preferences['shortcutWorkflows'], HomeHub.shortcutIds.toSet());
    if (next.length >= 12 && !next.containsKey(label)) {
      _message('الحد الأقصى 12 سلسلة');
      return;
    }
    next[label] = selected;
    await _writeSettings({...preferences, 'shortcutWorkflows': next});
  }

  bool _shortcutWorkflowRunning = false;

  Future<void> _runShortcutWorkflow(String name, List<String> steps) async {
    if (_shortcutWorkflowRunning) {
      _message('توجد سلسلة اختصارات قيد التشغيل بالفعل');
      return;
    }
    _shortcutWorkflowRunning = true;
    try {
      final accepted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('تنفيذ $name؟'),
                  content: Text(
                      'سيتم فتح الخطوات بالتتابع بعد العودة من كل شاشة:\n${steps.map((id) => '• ${shortcutNames[id] ?? id}').join('\n')}\nقد تتطلب بعض الخطوات تأكيدات إضافية.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('أوافق على الخطوات'))
                  ]));
      if (accepted != true || !mounted) return;
      for (var index = 0; index < steps.length; index++) {
        if (!mounted) break;
        final id = steps[index];
        // A search action leaves this route, so never continue a workflow after it.
        if (id == 'search' && index < steps.length - 1) {
          _message('البحث ينقل إلى شاشة أخرى؛ يجب جعله آخر خطوة.');
          break;
        }
        final reason = HomeShortcutContext.unavailableReason(id,
            hasSearch: widget.onSearch != null,
            hasLessons: nodes.any((n) => n['level'] == 5));
        if (reason != null) {
          _message('توقفت السلسلة: $reason');
          break;
        }
        if (index > 0) {
          final proceed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                      title: Text('الخطوة ${index + 1} من ${steps.length}'),
                      content: Text('هل تريد فتح ${shortcutNames[id] ?? id}؟'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('إيقاف')),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('متابعة'))
                      ]));
          if (proceed != true || !mounted) break;
        }
        await _openShortcut(id);
      }
    } finally {
      _shortcutWorkflowRunning = false;
    }
  }

  Future<void> _saveShortcutBackup() async {
    try {
      final data = HomeShortcutAdvanced.backup(
          settings: preferences, known: HomeHub.shortcutIds.toSet());
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ نسخة الاختصارات',
          fileName: 'smart_horizons_shortcuts.json',
          type: FileType.custom,
          allowedExtensions: ['json'],
          bytes: Uint8List.fromList(utf8.encode(data)));
      if (path != null && mounted) _message('تم حفظ النسخة الاحتياطية');
    } catch (e) {
      if (mounted) _message('تعذر حفظ النسخة: ${describeError(e)}');
    }
  }

  Future<void> _restoreShortcutBackup() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['json'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      if (picked.files.length != 1) {
        throw const FormatException('اختر ملفًا واحدًا فقط');
      }
      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.length > 65536) {
        throw const FormatException('ملف غير قابل للقراءة أو كبير');
      }
      final parsed = HomeShortcutAdvanced.restore(
          utf8.decode(bytes), HomeHub.shortcutIds.toSet());
      if (!mounted) return;
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('استعادة إعدادات الاختصارات؟'),
                  content: Text(
                      'الاختصارات: ${(parsed['shortcuts'] as List?)?.length ?? 0}، قواعد الظهور: ${(parsed['shortcutRules'] as List?)?.length ?? 0}، السلاسل: ${(parsed['shortcutWorkflows'] as Map?)?.length ?? 0}.\nستُستبدل الإعدادات الموجودة في الملف فقط. لن يُستورد سجل الاستخدام أو موافقة التتبع أو أي صلاحيات.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('استعادة'))
                  ]));
      if (ok == true && mounted) {
        await _writeSettings({...preferences, ...parsed});
        if (mounted) _message('تمت الاستعادة');
      }
    } catch (e) {
      if (mounted) _message('تعذر استعادة النسخة: ${describeError(e)}');
    }
  }

  Future<void> _exportShortcutData() async {
    final data = HomeShortcutAdvanced.backup(
        settings: preferences, known: HomeHub.shortcutIds.toSet());
    await Clipboard.setData(ClipboardData(text: data));
    if (mounted) {
      _message('تم نسخ إعدادات الاختصارات الموحدة دون سجل الاستخدام');
    }
  }

  Future<void> _importShortcutData() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: const Text('استيراد اختصارات JSON'),
                content: SizedBox(
                    width: 460,
                    child: TextField(
                        controller: controller,
                        maxLines: 9,
                        maxLength: 65536,
                        decoration: const InputDecoration(
                            hintText:
                                'ألصق النسخة الموحدة أو النسخة القديمة'))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('فحص البيانات'))
                ])));
    final source = controller.text;
    controller.dispose();
    if (confirmed != true || !mounted) return;
    try {
      final parsed =
          HomeShortcutAdvanced.restore(source, HomeHub.shortcutIds.toSet());
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تأكيد استعادة الاختصارات'),
                  content: const Text(
                      'سيتم استبدال الإعدادات الموجودة في النسخة فقط. لن تُستورد بيانات الاستخدام أو موافقة التتبع.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('استعادة'))
                  ]));
      if (ok == true && mounted) {
        await _writeSettings({...preferences, ...parsed});
      }
    } catch (e) {
      if (mounted) _message('تعذر الاستيراد: ${describeError(e)}');
    }
  }

  Future<void> _saveShortcutProfile() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
              title: const Text('حفظ ملف اختصارات'),
              content: TextField(
                  controller: controller,
                  maxLength: 32,
                  decoration: const InputDecoration(labelText: 'اسم الملف')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, controller.text),
                    child: const Text('حفظ')),
              ],
            )));
    controller.dispose();
    if (name == null || !mounted) return;
    try {
      final profiles = HomeShortcutProfiles.save(
          preferences['shortcutProfiles'],
          name,
          preferences['shortcuts'],
          preferences['shortcutStyles'],
          HomeHub.shortcutIds.toSet());
      await _writeSettings({...preferences, 'shortcutProfiles': profiles});
    } on FormatException catch (e) {
      _message(e.message);
    }
  }

  Future<void> _applyShortcutProfile(Map<String, dynamic> profile) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('تطبيق ملف الاختصارات'),
              content: const Text(
                  'سيُستبدل ترتيب الاختصارات وألوانها وأسماؤها فقط. لن تتغير المهام أو البيانات.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('تطبيق')),
              ],
            ));
    if (confirmed != true || !mounted) return;
    await _writeSettings({
      ...preferences,
      'shortcuts': HomeShortcutProfiles.cleanIds(
          profile['shortcuts'], HomeHub.shortcutIds.toSet()),
      'shortcutStyles': HomeShortcutStyles.normalize(
          profile['styles'], HomeHub.shortcutIds.toSet()),
    });
  }

  Future<void> _deleteShortcutProfile(String name) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('حذف ملف الاختصارات؟'),
              content: Text(
                  'سيُحذف الملف «$name» فقط، ولن تتغير الاختصارات الحالية.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('حذف')),
              ],
            ));
    if (confirmed != true || !mounted) return;
    final profiles = HomeShortcutProfiles.normalize(
        preferences['shortcutProfiles'], HomeHub.shortcutIds.toSet());
    profiles.remove(name);
    await _writeSettings({...preferences, 'shortcutProfiles': profiles});
  }

  static IconData _shortcutIcon(String? key) => switch (key) {
        'star' => Icons.star_outline,
        'bolt' => Icons.bolt,
        'book' => Icons.menu_book_outlined,
        'task' => Icons.task_alt,
        'chart' => Icons.insights_outlined,
        'search' => Icons.search,
        'flag' => Icons.flag_outlined,
        _ => Icons.bookmark_border,
      };

  Map<String, Map<String, String>> styleMap() => HomeShortcutStyles.normalize(
      preferences['shortcutStyles'], HomeHub.shortcutIds.toSet());

  /// Edits a shortcut's label and colour. Saved only on confirmation; the target screen is never changed.
  Future<void> _editShortcutStyle(String id) async {
    final current = styleMap()[id] ?? {};
    final name = TextEditingController(text: current['label'] ?? '');
    var color = current['color'] ?? 'default';
    var icon = current['icon'] ?? 'default';
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [name],
            child: StatefulBuilder(
                builder: (ctx, update) => AlertDialog(
                        title: Text('تعديل ${shortcutNames[id] ?? id}'),
                        content: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              TextField(
                                  controller: name,
                                  maxLength: HomeShortcutStyles.maxLabelLength,
                                  decoration: const InputDecoration(
                                      labelText: 'اسم مختصر (اختياري)')),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, children: [
                                for (final c in HomeShortcutStyles.colors)
                                  ChoiceChip(
                                      label:
                                          Text(c == 'default' ? 'افتراضي' : c),
                                      selected: color == c,
                                      onSelected: (_) =>
                                          update(() => color = c))
                              ]),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, children: [
                                for (final i in HomeShortcutStyles.icons)
                                  ChoiceChip(
                                      avatar: Icon(_shortcutIcon(i), size: 18),
                                      label:
                                          Text(i == 'default' ? 'افتراضية' : i),
                                      selected: icon == i,
                                      onSelected: (_) => update(() => icon = i))
                              ]),
                            ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حفظ')),
                        ]))));
    if (ok != true || !mounted) return;
    try {
      final next = HomeShortcutStyles.withStyle(
          styleMap(), id, HomeHub.shortcutIds.toSet(),
          label: name.text, color: color, icon: icon);
      await _writeSettings({...preferences, 'shortcutStyles': next});
    } catch (e) {
      _message(e is FormatException
          ? e.message
          : 'تعذر حفظ الاختصار: ${describeError(e)}');
    }
  }

  /// Lets the learner pick a lesson, then opens its reading screen.
  Future<void> _openLessonPicker() async {
    final lessons = nodes.where((n) => n['level'] == 5).take(200).toList();
    if (lessons.isEmpty) {
      _message('لا توجد دروس محفوظة بعد.');
      return;
    }
    final id = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('اختر درساً'),
                content: SizedBox(
                    width: 420,
                    height: 420,
                    child: HorizonListView.children(children: [
                      for (final n in lessons)
                        ListTile(
                            title: Text(n['title']?.toString() ?? 'درس'),
                            onTap: () =>
                                Navigator.pop(ctx, n['id']?.toString())),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء'))
                ]));
    if (id == null || id.isEmpty || !mounted) return;
    await _open(LessonReadingScreen(store: widget.store, lessonId: id));
  }

  /// Runs a shortcut. A refused or failed run always shows its reason, so a
  /// shortcut never fails silently (from the screen or from the launcher).
  Future<void> _openShortcut(String id) async {
    if (!HomeHub.shortcutIds.contains(id)) {
      _message('اختصار غير معروف');
      return;
    }
    final name = shortcutNames[id] ?? id;
    final reason = HomeShortcutContext.unavailableReason(id,
        hasSearch: widget.onSearch != null,
        hasLessons: nodes.any((n) => n['level'] == 5));
    if (reason != null) {
      _message('تعذر تشغيل «$name»: $reason');
      return;
    }
    try {
      await _runShortcut(id);
    } catch (e) {
      _message('تعذر تشغيل «$name»: ${describeError(e)}');
    }
  }

  Future<void> _runShortcut(String id) async {
    if (preferences['shortcutTracking'] == true) {
      await _writeSettings({
        ...preferences,
        'shortcutUsage': HomeShortcutAdvanced.record(
            preferences['shortcutUsage'],
            id,
            DateTime.now(),
            HomeHub.shortcutIds.toSet())
      });
    }
    switch (id) {
      case 'add_task':
        await _addTask();
        break;
      case 'summary':
        await _open(KnowledgeStudioScreen(store: widget.store));
        break;
      case 'open_lesson':
        await _openLessonPicker();
        break;
      case 'search':
        if (widget.onSearch == null) {
          _message('البحث غير متاح من هذه الشاشة');
          break;
        }
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onSearch!();
        break;
      case 'dashboard':
        await _open(LearnerDashboardScreen(store: widget.store));
        break;
      case 'learning':
        await _open(LearningGraphScreen(store: widget.store));
        break;
      case 'assessments':
        await _open(AssessmentInsightsScreen(store: widget.store));
        break;
      case 'planner':
        await _open(StudyPlannerScreen(store: widget.store));
        break;
      case 'workspace':
        await _open(StudyWorkspace(store: widget.store));
        break;
      case 'books':
        await _open(BookPublishingStudio(store: widget.store));
        break;
      case 'lectures':
        await _open(MediaStudio(store: widget.store));
        break;
      case 'appearance':
        await _open(AppearanceScreen(appearance: widget.appearance));
        break;
      case 'focus':
        await _open(HomeFocusScreen(store: widget.store));
        break;
      case 'coach':
        await _open(HomeCoachScreen(store: widget.store));
        break;
      case 'alerts':
        await _open(HomeAlertsScreen(store: widget.store));
        break;
      case 'layout':
        await _open(HomeLayoutEditorScreen(store: widget.store));
        break;
      case 'goals':
        await _open(HomeGoalsScreen(store: widget.store));
        break;
      case 'resume':
        await _open(HomeResumeScreen(store: widget.store));
        break;
      case 'day':
        await _open(HomeJourneyScreen(store: widget.store));
        break;
      case 'doctor':
        await _open(HomeDoctorScreen(store: widget.store));
        break;
    }
  }
}

class _EmptyBlock extends StatelessWidget {
  const _EmptyBlock(this.message);
  final String message;
  @override
  Widget build(BuildContext context) =>
      HorizonEmptyState(icon: Icons.inbox_outlined, title: message);
}

/// One metric as a compact row: icon badge, the value large, and the label under it.
class _CompactMetric extends StatelessWidget {
  const _CompactMetric(
      {required this.title,
      required this.value,
      required this.icon,
      this.hint});
  final String title;
  final String value;
  final IconData icon;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HorizonPanel(
        child: Row(children: [
      Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: .12),
              borderRadius: AcademyDesignMetrics.scaled(context, 14)),
          child: Icon(icon, color: theme.colorScheme.primary)),
      const SizedBox(width: 12),
      Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
            FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800))),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium),
            if (hint != null) Text(hint!, style: theme.textTheme.bodySmall),
          ])),
    ]));
  }
}
