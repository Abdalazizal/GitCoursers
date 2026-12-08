import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_datetime_control.dart';
import '../../app/widgets/academy_premium_menu.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/home/home_alerts.dart';
import '../../core/home/home_hub.dart';
import '../../core/learning/study_plan.dart';
import '../../core/home/home_plan_coordinator.dart';
import '../../core/learning/recurring_sessions.dart';
import '../../core/learning/spaced_review.dart';
import '../../core/notifications/local_reminders.dart';
import '../../core/notifications/notification_preferences.dart';
import '../../core/learning/study_planner.dart';
import '../../core/storage/local_store.dart';
import '../workspace/study_planner_screen.dart';

import '../../core/errors/academy_error_text.dart';

class HomeAlertsScreen extends StatefulWidget {
  const HomeAlertsScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeAlertsScreen> createState() => _HomeAlertsScreenState();
}

class _HomeAlertsScreenState extends State<HomeAlertsScreen> {
  List<Map<String, dynamic>> plan = [];
  List<Map<String, dynamic>> sessions = [];
  List<Map<String, dynamic>> snoozes = [];
  String? error;
  bool syncing = false;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    try {
      final p = widget.store.readRecords(StudyPlan.key);
      final s = widget.store.readRecords(StudyPlanner.sessionsKey);
      final z = widget.store.readRecords(HomeAlerts.key);
      if (StudyPlan.validate(p).isNotEmpty ||
          HomeAlerts.validateSnoozes(z).isNotEmpty ||
          s.any((row) => !StudyPlanner.validSession(row))) {
        throw const FormatException('invalid alerts records');
      }
      setState(() {
        plan = p;
        sessions = s;
        snoozes = z;
        error = null;
      });
    } catch (_) {
      setState(() => error = 'تعذر قراءة البيانات. لن نستبدلها أو نعدلها.');
    }
  }

  Future<void> _syncPhone() async {
    if (syncing || error != null) return;
    if (!LocalReminders.instance.supported) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'إشعارات النظام مدعومة على Android فقط؛ تبقى التذكيرات داخل التطبيق متاحة.')));
      }
      return;
    }
    setState(() => syncing = true);
    try {
      final settings = widget.store.readRecords(StudyPlanner.settingsKey);
      if (settings.length > 1) {
        throw const FormatException('إعدادات تنبيه غير صالحة');
      }
      final prefs = NotificationPreferences.normalize(
          settings.isEmpty ? null : settings.single);
      final enabled = settings.isEmpty || settings.single['enabled'] != false;
      final rawBefore =
          settings.isEmpty ? null : settings.single['minutesBefore'];
      final before = rawBefore is int && rawBefore >= 0 && rawBefore <= 480
          ? rawBefore
          : 15;
      final current = widget.store.readRecords(StudyPlanner.sessionsKey);
      if (current.any((row) => !StudyPlanner.validSession(row))) {
        throw const FormatException(
            'الجلسات غير صالحة، لا يمكن جدولة التذكيرات');
      }
      final now = DateTime.now();
      final expanded = RecurringSessions.expand(
          current,
          now.subtract(const Duration(hours: 2)),
          now.add(const Duration(days: 30)));
      await LocalReminders.instance.sync(expanded,
          enabled: enabled, minutesBefore: before, preferences: prefs);
      await LocalReminders.instance.syncReview(
          questions: widget.store.readRecords('stage3_questions'),
          states: widget.store.readRecords(SpacedReview.key),
          preferences: prefs);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم تحديث إشعارات Android وفق إعدادات التقويم.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر تحديث إشعارات Android: ${describeError(e)}')));
      }
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> _snooze(String id) async {
    if (error != null) return;
    try {
      final until = await HorizonDateTimeControl.pick(context,
          initial: DateTime.now().add(const Duration(hours: 2)),
          firstDate: DateTime.now(),
          lastDate: DateTime.now().add(const Duration(days: 365)));
      if (until == null) return;
      final updated = HomeAlerts.snooze(snoozes, id, until);
      if (HomeAlerts.validateSnoozes(updated).isNotEmpty) {
        throw const FormatException('invalid snooze');
      }
      await widget.store.writeRecords(HomeAlerts.key, updated);
      if (mounted) setState(() => snoozes = updated);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر تأجيل العرض: ${describeError(e)}')));
      }
    }
  }

  Future<void> _complete(String id) async {
    if (error != null) return;
    final accept = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('اعتماد إنجاز المهمة؟'),
                content: const Text('ستُحدّث حالة المهمة في الخطة الدراسية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إكمال'))
                ]));
    if (accept != true) return;
    try {
      final updated = HomeHub.completeTask(plan, id, true, DateTime.now());
      final result = await HomePlanCoordinator.commit(
          store: widget.store,
          before: plan,
          after: updated,
          sessions: sessions);
      if (mounted) {
        setState(() {
          plan = updated;
          sessions = result.sessions;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('لم تُحفظ حالة المهمة: ${describeError(e)}')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = HomeAlerts.upcoming(
        plan: plan, sessions: sessions, snoozes: snoozes, now: DateTime.now());
    return Scaffold(
        appBar:
            AcademyAppBar(title: const Text('مركز التذكيرات الذكي'), actions: [
          IconButton(
              onPressed: _reload,
              tooltip: 'تحديث',
              icon: const Icon(Icons.refresh)),
        ]),
        body: HorizonListView
            .children(padding: const EdgeInsets.all(18), children: [
          const HorizonNotice(
              icon: Icons.notifications_active_outlined,
              title: 'تذكيرات قابلة للتنفيذ',
              body:
                  'تجمع مهام الخطة والجلسات خلال سبعة أيام. التأجيل هنا يخص عرض القائمة فقط؛ إشعارات Android تُدار من شاشة التقويم.'),
          if (error != null)
            HorizonNotice(
                icon: Icons.warning_amber, title: error!, isError: true),
          if (rows.isEmpty)
            HorizonEmptyState(
                icon: Icons.inbox_outlined,
                title: 'لا توجد تذكيرات ظاهرة في هذه الفترة.'),
          for (final row in rows)
            HorizonListRow(
                leading: Icon(row['overdue'] == true
                    ? Icons.priority_high
                    : Icons.event_note_outlined),
                title: Text(row['title']?.toString() ?? 'تذكير'),
                subtitle: Text(
                    '${row['overdue'] == true ? 'متأخر • ' : ''}${row['due']}'),
                trailing: PopupMenuButton<String>(
                    constraints: const BoxConstraints(
                        minWidth: 210, maxWidth: 350, maxHeight: 430),
                    position: PopupMenuPosition.under,
                    tooltip: 'إجراءات',
                    onSelected: (choice) {
                      if (choice == 'snooze') _snooze(row['id'].toString());
                      if (choice == 'complete') {
                        _complete(row['sourceId'].toString());
                      }
                      if (choice == 'calendar') {
                        Navigator.of(context)
                            .push(MaterialPageRoute(
                                builder: (_) =>
                                    StudyPlannerScreen(store: widget.store)))
                            .then((_) => _reload());
                      }
                    },
                    itemBuilder: (_) => [
                          if (row['type'] == 'task')
                            AcademyPremiumMenu.action<String>(
                                'complete', 'إكمال المهمة', Icons.tune_rounded),
                          AcademyPremiumMenu.action<String>(
                              'snooze',
                              'اختيار تاريخ ووقت التأجيل',
                              Icons.snooze_rounded),
                          AcademyPremiumMenu.action<String>('calendar',
                              'فتح التقويم والتذكيرات', Icons.tune_rounded),
                        ])),
          const SizedBox(height: 8),
          if (LocalReminders.instance.supported)
            FilledButton.tonalIcon(
                onPressed: syncing || error != null ? null : _syncPhone,
                icon: const Icon(Icons.sync_outlined),
                label: Text(syncing
                    ? 'تحديث التذكيرات…'
                    : 'تحديث إشعارات Android الآن')),
          FilledButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => StudyPlannerScreen(store: widget.store)));
                if (mounted) _reload();
              },
              icon: const Icon(Icons.settings_outlined),
              label: const Text('إعدادات تنبيهات Android والتقويم')),
        ]));
  }
}
