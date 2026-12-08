import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:async';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/storage/local_store.dart';
import '../../core/home/home_alerts.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/study_planner.dart';
import '../../core/calendar/academic_calendar.dart';
import '../../core/calendar/calendar_reminder_rules.dart';

import '../../core/errors/academy_error_text.dart';

class NotificationCenter extends StatefulWidget {
  const NotificationCenter(
      {super.key, required this.store, this.initialTab = 0});
  final LocalStore store;

  /// 0 notifications, 1 drafts, 2 delivery channels.
  final int initialTab;
  @override
  State<NotificationCenter> createState() => _NotificationCenterState();
}

class _NotificationCenterState extends State<NotificationCenter> {
  static const readKey = 'notifications_read_v1',
      draftsKey = 'message_drafts_v1';
  List<Map<String, dynamic>> feed = [], read = [], drafts = [], snoozes = [];
  String? error;
  bool busy = false, unreadOnly = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(_load);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _load() {
    try {
      final plan = widget.store.readRecords(StudyPlan.key),
          sessions = widget.store.readRecords(StudyPlanner.sessionsKey),
          events = widget.store.readRecords(AcademicCalendar.key);
      snoozes = widget.store.readRecords(HomeAlerts.key);
      read = widget.store.readRecords(readKey);
      drafts = widget.store.readRecords(draftsKey);
      if (StudyPlan.validate(plan).isNotEmpty ||
          AcademicCalendar.validate(events).isNotEmpty ||
          HomeAlerts.validateSnoozes(snoozes).isNotEmpty) {
        throw const FormatException('مصدر تنبيهات غير صالح');
      }
      final now = DateTime.now();
      feed = HomeAlerts.upcoming(
          plan: plan, sessions: sessions, snoozes: snoozes, now: now);
      final calendarOccurrences = AcademicCalendar.occurrences(
          events,
          now.subtract(const Duration(days: 1)),
          now.add(const Duration(days: 7)));
      final alarms = CalendarReminderRules.upcoming(
          calendarOccurrences, now.subtract(const Duration(hours: 24)),
          maxCount: 80);
      for (final alarm in alarms) {
        feed.add({
          'id': 'calendar-reminder:${alarm.identity}',
          'title':
              '${alarm.title} · ${CalendarReminderRules.choices[alarm.minutesBefore]}',
          'due': alarm.notifyAtUtc.toIso8601String(),
          'type': 'calendar_reminder',
        });
      }
      // Older appointments without reminder settings retain their previous
      // calendar entry, so the notification center never loses legacy events.
      for (final e in calendarOccurrences) {
        if (e['status'] == 'done' ||
            CalendarReminderRules.offsets(e).isNotEmpty) {
          continue;
        }
        feed.add({
          'id': 'calendar:${e['id']}:${e['instanceStartUtc'] ?? e['startUtc']}',
          'title': e['title'],
          'due': e['instanceStartUtc'] ?? e['startUtc'],
          'type': 'calendar',
        });
      }
      // Merge calendar alarms, study sessions and tasks in due-time order.
      // The sort is presentation-only and never changes persisted records.
      feed.sort((a, b) {
        final left =
            DateTime.tryParse((a['sortAt'] ?? a['due'])?.toString() ?? '');
        final right =
            DateTime.tryParse((b['sortAt'] ?? b['due'])?.toString() ?? '');
        if (left == null) return right == null ? 0 : 1;
        if (right == null) return -1;
        return left.compareTo(right);
      });
      error = null;
    } catch (e) {
      error = 'تعذر قراءة بعض مصادر التنبيهات: ${describeError(e)}';
    }
  }

  void notify(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> _mark(Map<String, dynamic> n) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final raw = widget.store.read(readKey);
      final old = widget.store.readRecords(readKey);
      if (!old.any((r) => r['id'] == n['id'])) {
        await widget.store.writeRecordsBatch({
          readKey: [
            ...old,
            {
              'id': n['id'],
              'title': n['title'],
              'readAt': DateTime.now().toUtc().toIso8601String()
            }
          ]
        }, expectedRaw: {
          readKey: raw
        });
      }
      if (mounted) setState(_load);
    } catch (e) {
      notify('تعذر تحديث القراءة: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _draft() async {
    final title = TextEditingController(),
        body = TextEditingController(),
        to = TextEditingController();
    try {
      final ok = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, body, to],
              child: AlertDialog(
                  title: const Text('مسودة رسالة — لا تُرسل خارجيًا'),
                  content: SizedBox(
                      width: 580,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: title,
                            decoration:
                                const InputDecoration(labelText: 'الموضوع')),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: to,
                            decoration: const InputDecoration(
                                labelText: 'المستلم المقصود')),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            controller: body,
                            maxLines: 6,
                            decoration:
                                const InputDecoration(labelText: 'الرسالة')),
                        const Text(
                            'الحفظ محلي فقط. إرسال البريد يتطلب تهيئة مزود خدمة وصلاحيات الحساب.')
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حفظ المسودة'))
                  ])));
      if (ok != true) return;
      if (title.text.trim().isEmpty || body.text.trim().isEmpty) {
        notify('الموضوع والرسالة مطلوبان');
        return;
      }
      final raw = widget.store.read(draftsKey),
          old = widget.store.readRecords(draftsKey);
      await widget.store.writeRecordsBatch({
        draftsKey: [
          ...old,
          {
            'id': DateTime.now().microsecondsSinceEpoch.toString(),
            'title': title.text.trim(),
            'body': body.text.trim(),
            'to': to.text.trim(),
            'status': 'draft',
            'createdAt': DateTime.now().toUtc().toIso8601String()
          }
        ]
      }, expectedRaw: {
        draftsKey: raw
      });
      if (mounted) setState(_load);
    } catch (e) {
      notify('تعذر حفظ المسودة: ${describeError(e)}');
    } finally {
      title.dispose();
      body.dispose();
      to.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = feed
        .where((n) => !unreadOnly || !read.any((r) => r['id'] == n['id']))
        .toList();
    return DefaultTabController(
        length: 3,
        initialIndex: widget.initialTab.clamp(0, 2).toInt(),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('مركز التنبيهات والرسائل'),
                bottom: const TabBar(tabs: [
                  Tab(text: 'التنبيهات'),
                  Tab(text: 'المسودات'),
                  Tab(text: 'القنوات')
                ])),
            body: TabBarView(children: [
              Column(children: [
                SwitchListTile(
                    title: const Text('غير المقروءة فقط'),
                    value: unreadOnly,
                    onChanged: (v) => setState(() => unreadOnly = v)),
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.all(16), child: Text(error!)),
                Expanded(
                    child: visible.isEmpty
                        ? const Center(
                            child:
                                Text('لا توجد تنبيهات مستحقة من خطتك ومواعيدك'))
                        : HorizonListView.children(
                            children: visible
                                .map((n) => HorizonPanel(
                                    padding: EdgeInsets.zero,
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 5),
                                    child: HorizonListRow(
                                        leading: Icon(read
                                                .any((r) => r['id'] == n['id'])
                                            ? Icons.mark_email_read
                                            : Icons
                                                .notifications_active_outlined),
                                        title: Text(n['title'].toString()),
                                        subtitle: Text(n['due'].toString()),
                                        trailing: TextButton(
                                            onPressed:
                                                busy ? null : () => _mark(n),
                                            child: const Text('تمت القراءة')))))
                                .toList()))
              ]),
              Column(children: [
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton.icon(
                        onPressed: _draft,
                        icon: const Icon(Icons.edit_note),
                        label: const Text('مسودة جديدة'))),
                Expanded(
                    child: HorizonListView.children(
                        children: drafts.reversed
                            .map((d) => ExpansionTile(
                                    title: Text(d['title']),
                                    subtitle: Text('مسودة محفوظة · ${d['to']}'),
                                    children: [
                                      Padding(
                                          padding: const EdgeInsets.all(20),
                                          child: SelectableText(d['body']))
                                    ]))
                            .toList()))
              ]),
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HorizonListRow(
                            leading: Icon(Icons.check_circle_outline),
                            title: Text('التنبيهات الداخلية'),
                            subtitle: Text(
                                'تعرض مهام الخطة وجلسات الدراسة ومواعيد التقويم عند فتح التطبيق.')),
                        HorizonListRow(
                            leading: Icon(Icons.link_off),
                            title: Text('البريد وWhatsApp'),
                            subtitle: Text(
                                'غير متصلين. لا يحدث إرسال أو تسجيل تسليم وهمي.')),
                        HorizonListRow(
                            leading: Icon(Icons.phone_android),
                            title: Text('تنبيهات النظام'),
                            subtitle: Text(
                                'جدولة Android متاحة من مخطط الدراسة ومن التقويم عند تفعيلها والسماح بالإشعارات. ليست تنبيهات دفع للمتصفح.'))
                      ]))
            ])));
  }
}
