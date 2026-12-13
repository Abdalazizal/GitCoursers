import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/learning/calendar_session_query.dart';
import '../../core/learning/study_duration.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../core/learning/recurring_sessions.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/notifications/local_reminders.dart';
import '../../core/notifications/notification_preferences.dart';
import '../../core/notifications/reminder_schedule.dart';
import '../../core/notifications/review_notification_schedule.dart';
import '../../core/learning/spaced_review.dart';
import 'package:flutter/material.dart';
import '../../core/learning/study_planner.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/plan_session_sync.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

class StudyPlannerScreen extends StatefulWidget {
  const StudyPlannerScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<StudyPlannerScreen> createState() => _StudyPlannerScreenState();
}

class _StudyPlannerScreenState extends State<StudyPlannerScreen> {
  List<Map<String, dynamic>> sessions = [];
  bool remindersEnabled = true;
  int minutesBefore = 15;
  Map<String, dynamic> preferences = NotificationPreferences.defaults();
  DateTime selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  String? error;
  String notificationStatus = 'إشعارات الهاتف: لم تتم المزامنة';
  final calendarSearchController = TextEditingController();
  String calendarSearch = '';
  String calendarStatus = 'all';
  String calendarPriority = 'all';
  String calendarOrder = 'date';

  @override
  void dispose() {
    calendarSearchController.dispose();
    super.dispose();
  }

  Future<void> _syncNotifications() async {
    if (!LocalReminders.instance.supported) {
      if (mounted) {
        setState(() => notificationStatus =
            'إشعارات الهاتف متاحة على Android فقط؛ التذكيرات داخل التطبيق مستمرة.');
      }
      return;
    }
    try {
      await LocalReminders.instance.sync(
          RecurringSessions.expand(
              sessions,
              DateTime.now().subtract(const Duration(hours: 2)),
              DateTime.now().add(const Duration(days: 30))),
          enabled: remindersEnabled,
          minutesBefore: minutesBefore,
          preferences: preferences);
      final questions = widget.store.readRecords('stage3_questions');
      final states = widget.store.readRecords(SpacedReview.key);
      await LocalReminders.instance.syncReview(
          questions: questions, states: states, preferences: preferences);
      if (mounted) {
        setState(() => notificationStatus =
            'تمت مزامنة تنبيهات الدراسة والاختبارات والمراجعة');
      }
    } catch (e) {
      if (mounted) {
        setState(() => notificationStatus =
            'تعذر تفعيل إشعارات الهاتف: ${describeError(e)}');
      }
    }
  }

  @override
  void initState() {
    super.initState();
    try {
      sessions = widget.store.readRecords(StudyPlanner.sessionsKey);
      final settings = widget.store.readRecords(StudyPlanner.settingsKey);
      if (settings.isNotEmpty) {
        preferences = NotificationPreferences.normalize(settings.first);
        remindersEnabled = settings.first['enabled'] != false;
        final value = settings.first['minutesBefore'];
        if (value is int && value >= 0 && value <= 480) minutesBefore = value;
      }
    } catch (_) {
      error = 'تعذر قراءة الجدول؛ تم تعطيل التعديل لحماية البيانات.';
    }
    // Refresh reminders when the planner opens, including after an app restart.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && error == null) _syncNotifications();
    });
  }

  /// Reload persisted sessions and reminder preferences, not just repaint widgets.
  Future<void> _refreshCalendar() async {
    try {
      final fresh = widget.store.readRecords(StudyPlanner.sessionsKey);
      final saved = widget.store.readRecords(StudyPlanner.settingsKey);
      if (!mounted) return;
      setState(() {
        sessions = fresh;
        error = null;
        if (saved.isNotEmpty) {
          preferences = NotificationPreferences.normalize(saved.first);
          remindersEnabled = saved.first['enabled'] != false;
          final value = saved.first['minutesBefore'];
          if (value is int && value >= 0 && value <= 480) minutesBefore = value;
        }
      });
      await _syncNotifications();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تم تحديث التقويم: ${fresh.length} جلسة محفوظة')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر قراءة بيانات التقويم: ${describeError(e)}')));
      }
    }
  }

  Future<bool> _saveSessions(List<Map<String, dynamic>> next) async {
    if (error != null) return false;
    try {
      await widget.store.writeRecords(StudyPlanner.sessionsKey, next);
      // Calendar completion is propagated only to linked plan tasks.
      // If the plan is invalid, preserve the calendar save and report the issue.
      try {
        final plan = widget.store.readRecords(StudyPlan.key);
        final updated = PlanSessionSync.reconcile(plan, next);
        if (updated.toString() != plan.toString()) {
          await widget.store.writeRecords(StudyPlan.key, updated);
        }
      } catch (syncError) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                  'حُفظ التقويم، لكن تعذرت مزامنة الخطة: ${describeError(syncError)}')));
        }
      }
      if (mounted) setState(() => sessions = next);
      await _syncNotifications();
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تعذر حفظ الجلسات')));
      }
      return false;
    }
  }

  Future<void> _saveSettings() async {
    try {
      await widget.store.writeRecords(StudyPlanner.settingsKey, [
        {
          'enabled': remindersEnabled,
          'minutesBefore': minutesBefore,
          ...preferences
        }
      ]);
      await _syncNotifications();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر حفظ إعدادات التذكير')));
      }
    }
  }

  /// A duration selector rather than a wall-clock selector: reminders can be
  /// configured from 0 to 8 hours before a session in one-minute increments.
  Future<void> _pickReminderLead() async {
    final hours = TextEditingController(text: '${minutesBefore ~/ 60}');
    final minutes = TextEditingController(text: '${minutesBefore % 60}');
    try {
      final chosen = await horizonShowDialog<int>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [hours, minutes],
              child: AlertDialog(
                title: const Text('موعد تذكير الجلسة'),
                content: SizedBox(
                    width: 360,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text(
                          'اختر المدة قبل بدء الجلسة؛ صفر يعني عند بداية الجلسة.'),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: TextField(
                                inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                                controller: hours,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'الساعات (0–8)'))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: TextField(
                                inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                                controller: minutes,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'الدقائق (0–59)'))),
                      ]),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        final h = int.tryParse(hours.text.trim());
                        final m = int.tryParse(minutes.text.trim());
                        if (h == null ||
                            m == null ||
                            h < 0 ||
                            h > 8 ||
                            m < 0 ||
                            m > 59 ||
                            h * 60 + m > 480) {
                          ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                              content: Text(
                                  'أدخل مدة بين صفر و8 ساعات، والدقائق بين 0 و59')));
                          return;
                        }
                        Navigator.pop(ctx, h * 60 + m);
                      },
                      child: const Text('اعتماد')),
                ],
              )));
      if (chosen == null || !mounted) return;
      setState(() => minutesBefore = chosen);
      await _saveSettings();
    } finally {
      hours.dispose();
      minutes.dispose();
    }
  }

  Future<void> _pickQuietTime(String key) async {
    final current = preferences[key] as int;
    final selected = await horizonShowTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60));
    if (selected == null || !mounted) return;
    setState(() => preferences[key] = selected.hour * 60 + selected.minute);
    await _saveSettings();
  }

  Future<void> _edit([int? index]) async {
    if (error != null) return;
    final old = index == null ? <String, dynamic>{} : sessions[index];
    final title = TextEditingController(text: old['title']?.toString() ?? '');
    final subject =
        TextEditingController(text: old['subject']?.toString() ?? '');
    final existingSeconds = old.isEmpty
        ? 2700
        : StudyDuration.seconds(old, minutesKey: 'durationMinutes');
    final duration =
        TextEditingController(text: (existingSeconds ~/ 60).toString());
    final secondsInput =
        TextEditingController(text: (existingSeconds % 60).toString());
    var start = StudyPlanner.parseTime(old['startsAt']) ??
        DateTime.now().add(const Duration(hours: 1));
    var priority = old['priority']?.toString() ?? 'normal';
    var category = old['category'] == 'exam' ? 'exam' : 'study';
    var repeat = RecurringSessions.modes.contains(old['repeat'])
        ? old['repeat'].toString()
        : 'none';
    var sessionReminderEnabled = old['reminderEnabled'] != false;
    final reminderLead = TextEditingController(
        text: (old['reminderMinutesBefore'] is int
                ? old['reminderMinutesBefore'] as int
                : minutesBefore)
            .toString());
    final reminderLeads = TextEditingController(
        text: (old['reminderLeadsMinutes'] is List
            ? (old['reminderLeadsMinutes'] as List).join('، ')
            : reminderLead.text));
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
                  controllers: [
                    title,
                    subject,
                    duration,
                    secondsInput,
                    reminderLead,
                    reminderLeads
                  ],
                  child: StatefulBuilder(
                    builder: (ctx, update) => AlertDialog(
                        title:
                            Text(index == null ? 'جلسة جديدة' : 'تعديل الجلسة'),
                        content: SizedBox(
                            width: 440,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: title,
                                      decoration: const InputDecoration(
                                          labelText: 'عنوان الجلسة')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: subject,
                                      decoration: const InputDecoration(
                                          labelText: 'المادة')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: duration,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText: 'الدقائق (0–480)')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: secondsInput,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText: 'الثواني (0–59)')),
                                  const SizedBox(height: 12),
                                  HorizonListRow(
                                      title: const Text('التاريخ والوقت'),
                                      subtitle: Text(
                                          '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}  ${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}'),
                                      trailing: const Icon(Icons.edit_calendar),
                                      onTap: () async {
                                        final day = await horizonShowDatePicker(
                                            context: ctx,
                                            initialDate: start,
                                            firstDate: DateTime(2020),
                                            lastDate: DateTime(2100));
                                        if (day == null || !ctx.mounted) return;
                                        final time =
                                            await horizonShowTimePicker(
                                                context: ctx,
                                                initialTime:
                                                    TimeOfDay.fromDateTime(
                                                        start));
                                        if (time != null) {
                                          update(() => start = DateTime(
                                              day.year,
                                              day.month,
                                              day.day,
                                              time.hour,
                                              time.minute));
                                        }
                                      }),
                                  AcademySelectField<String>(
                                      label: 'نوع الموعد',
                                      value: category,
                                      icon: Icons.event_note_outlined,
                                      options: const {
                                        'study': 'جلسة دراسة',
                                        'exam': 'اختبار'
                                      },
                                      onChanged: (value) {
                                        if (value != null) {
                                          update(() => category = value);
                                        }
                                      }),
                                  AcademySelectField<String>(
                                      label: 'التكرار',
                                      value: repeat,
                                      icon: Icons.repeat_rounded,
                                      options: const {
                                        'none': 'مرة واحدة',
                                        'daily': 'يومي',
                                        'weekly': 'أسبوعي'
                                      },
                                      onChanged: (value) {
                                        if (value != null) {
                                          update(() => repeat = value);
                                        }
                                      }),
                                  AcademySelectField<String>(
                                      label: 'الأولوية',
                                      value: priority,
                                      icon: Icons.flag_outlined,
                                      options: const {
                                        'low': 'منخفضة',
                                        'normal': 'عادية',
                                        'high': 'عالية'
                                      },
                                      onChanged: (value) {
                                        if (value != null) {
                                          update(() => priority = value);
                                        }
                                      }),
                                  SwitchListTile.adaptive(
                                      title: const Text('تذكير لهذه الجلسة'),
                                      subtitle: const Text(
                                          'يخضع أيضًا لمفتاح التذكيرات العام وأوقات الهدوء'),
                                      value: sessionReminderEnabled,
                                      onChanged: (value) => update(() =>
                                          sessionReminderEnabled = value)),
                                  if (sessionReminderEnabled)
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: reminderLead,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'التذكير قبل الموعد (بالدقائق)',
                                            helperText:
                                                'من 0 إلى 480 دقيقة؛ خاص بهذه الجلسة')),
                                  if (sessionReminderEnabled)
                                    TextField(
                                        controller: reminderLeads,
                                        // review-ok: comma-separated minutes; a number keyboard may
                                        // lack the comma key. Five values of up to three digits.
                                        maxLength: 40,
                                        textDirection: TextDirection.ltr,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'تذكيرات متعددة (بالدقائق)',
                                            helperText:
                                                'حتى 5 أوقات: 120, 30, 5, 0 — صفر عند البداية')),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حفظ'))
                        ]),
                  )));
      if (accepted != true || !mounted) return;
      final enteredMinutes = int.tryParse(duration.text.trim());
      final enteredSeconds = int.tryParse(secondsInput.text.trim());
      if (enteredMinutes == null ||
          enteredSeconds == null ||
          enteredMinutes < 0 ||
          enteredSeconds < 0 ||
          enteredSeconds > 59 ||
          enteredMinutes * 60 + enteredSeconds < 1 ||
          enteredMinutes * 60 + enteredSeconds > 28800) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('المدة من ثانية واحدة إلى 8 ساعات؛ الثواني بين 0 و59')));
        return;
      }
      final reminderLeadMinutes = int.tryParse(reminderLead.text.trim());
      if (reminderLeadMinutes == null ||
          reminderLeadMinutes < 0 ||
          reminderLeadMinutes > 480) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('وقت التذكير يجب أن يكون بين 0 و480 دقيقة')));
        return;
      }
      final parts = reminderLeads.text.trim().replaceAll('،', ',').split(',');
      final leads = parts.map((v) => int.tryParse(v.trim())).toList();
      if (leads.isEmpty ||
          leads.length > 5 ||
          leads.any((v) => v == null || v < 0 || v > 480) ||
          leads.toSet().length != leads.length) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('أدخل من 1 إلى 5 تذكيرات مختلفة بين 0 و480 دقيقة')));
        return;
      }
      final exactDuration = enteredMinutes * 60 + enteredSeconds;
      final item = <String, dynamic>{
        ...old,
        'id': old['id'] ?? DateTime.now().microsecondsSinceEpoch.toString(),
        'title': title.text.trim(),
        'subject': subject.text.trim(),
        'startsAt': start.toIso8601String(),
        'durationMinutes': StudyDuration.roundedMinutes(exactDuration),
        'durationSeconds': exactDuration,
        'priority': priority,
        'category': category,
        'repeat': repeat,
        'reminderEnabled': sessionReminderEnabled,
        'reminderMinutesBefore': reminderLeadMinutes,
        'reminderLeadsMinutes': leads.cast<int>(),
        'done': old['done'] == true
      };
      if (!StudyPlanner.validSession(item)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('أدخل عنواناً ومدة صحيحة من ثانية إلى 8 ساعات')));
        return;
      }
      final next = [...sessions];
      if (index == null) {
        next.add(item);
      } else {
        next[index] = item;
      }
      await _saveSessions(next);
    } finally {
      title.dispose();
      subject.dispose();
      duration.dispose();
      secondsInput.dispose();
      reminderLead.dispose();
      reminderLeads.dispose();
    }
  }

  Future<void> _editOccurrence(Map<String, dynamic> occurrence) async {
    final seriesId = occurrence['seriesId'];
    final key = occurrence['occurrenceKey']?.toString();
    if (seriesId == null || key == null) return;
    final index = sessions.indexWhere((s) => s['id'] == seriesId);
    if (index < 0) return;
    final title =
        TextEditingController(text: occurrence['title']?.toString() ?? '');
    var start = StudyPlanner.parseTime(occurrence['startsAt'])!;
    try {
      final action = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: const Text('تعديل هذا الموعد فقط'),
                        content:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.short)
                              ],
                              controller: title,
                              decoration: const InputDecoration(
                                  labelText: 'عنوان الموعد')),
                          ListTile(
                              title: const Text('موعد هذه الجلسة'),
                              subtitle: Text(start.toString().substring(0, 16)),
                              onTap: () async {
                                final day = await horizonShowDatePicker(
                                    context: ctx,
                                    initialDate: start,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2100));
                                if (day == null || !ctx.mounted) return;
                                final time = await horizonShowTimePicker(
                                    context: ctx,
                                    initialTime: TimeOfDay.fromDateTime(start));
                                if (time != null) {
                                  update(() => start = DateTime(
                                      day.year,
                                      day.month,
                                      day.day,
                                      time.hour,
                                      time.minute));
                                }
                              }),
                        ]),
                        actions: [
                          TextButton(
                              onPressed: () =>
                                  Navigator.pop(ctx, 'cancelOccurrence'),
                              child: const Text('إلغاء هذا الموعد')),
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('رجوع')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, 'save'),
                              child: const Text('حفظ')),
                        ],
                      ))));
      if (action == null || !mounted) return;
      if (action == 'save' && title.text.trim().isEmpty) return;
      final change = action == 'save'
          ? <String, dynamic>{
              'title': title.text.trim(),
              'startsAt': start.toIso8601String()
            }
          : <String, dynamic>{'cancelled': true};
      final next = [...sessions];
      next[index] =
          RecurringSessions.updateOccurrence(next[index], key, change);
      await _saveSessions(next);
    } finally {
      title.dispose();
    }
  }

  Future<void> _completeOccurrence(
      Map<String, dynamic> occurrence, bool done) async {
    final seriesId = occurrence['seriesId'];
    final key = occurrence['occurrenceKey']?.toString();
    if (seriesId == null || key == null) return;
    final index = sessions.indexWhere((s) => s['id'] == seriesId);
    if (index < 0) return;
    final next = [...sessions];
    next[index] =
        RecurringSessions.updateOccurrence(next[index], key, {'done': done});
    await _saveSessions(next);
  }

  Future<void> _restoreOccurrence(Map<String, dynamic> item) async {
    final index = sessions.indexWhere((s) => s['id'] == item['seriesId']);
    if (index < 0) return;
    final next = [...sessions];
    next[index] = RecurringSessions.restoreOccurrence(
        next[index], item['occurrenceKey'].toString());
    await _saveSessions(next);
  }

  Widget _occurrenceTile(Map<String, dynamic> item) => ListTile(
        leading: item['seriesId'] != null
            ? IconButton(
                icon: const Icon(Icons.check_circle_outline),
                tooltip: 'إكمال هذه الجلسة فقط',
                onPressed: () => _completeOccurrence(item, true))
            : const Icon(Icons.event),
        title: Text(item['title']?.toString() ?? ''),
        subtitle: Text(
            '${StudyPlanner.parseTime(item['startsAt'])!.hour.toString().padLeft(2, '0')}:${StudyPlanner.parseTime(item['startsAt'])!.minute.toString().padLeft(2, '0')} • ${item['subject'] ?? ''}'),
        trailing: item['seriesId'] != null
            ? IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'تعديل هذا الموعد فقط',
                onPressed: () => _editOccurrence(item))
            : null,
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final occurrences = RecurringSessions.expand(
        sessions,
        DateTime(selectedMonth.year, selectedMonth.month - 1),
        DateTime(selectedMonth.year, selectedMonth.month + 2));
    final archived = RecurringSessions.archived(sessions);
    final weekProgress = RecurringSessions.progress(
        sessions,
        DateTime(now.year, now.month, now.day - 6),
        DateTime(now.year, now.month, now.day + 1));
    final monthProgress = RecurringSessions.progress(sessions,
        DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 1));
    final notificationOccurrences = RecurringSessions.expand(
        sessions,
        now.subtract(const Duration(hours: 2)),
        now.add(const Duration(days: 30)));
    final due = StudyPlanner.reminders(notificationOccurrences, now,
        enabled: remindersEnabled, minutesBefore: minutesBefore);
    final sorted = CalendarSessionQuery.apply(sessions,
        search: calendarSearch,
        status: calendarStatus,
        priority: calendarPriority,
        order: calendarOrder);
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('التقويم الدراسي'),
            bottom: const HorizonAppBarAccent(),
            actions: [
              IconButton(
                  onPressed: _refreshCalendar,
                  tooltip: 'إعادة قراءة التقويم والتذكيرات',
                  icon: const Icon(Icons.refresh))
            ]),
        floatingActionButton: autoHideFab(error == null
            ? FloatingActionButton.extended(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('جلسة جديدة'))
            : null),
        body: HorizonListView
            .children(padding: const EdgeInsets.all(16), children: [
          if (error != null) HorizonPanel(child: Text(error!)),
          Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Theme.of(context).colorScheme.primaryContainer,
                    Theme.of(context).colorScheme.tertiaryContainer
                  ]),
                  borderRadius: AcademyDesignMetrics.scaled(context, 24)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مركز القيادة الدراسي',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    const Text(
                        'خطّط الجلسات، راقب التقدم، وتحكم بالتذكيرات من مكان واحد.'),
                    const SizedBox(height: 12),
                    HorizonFlow(spacing: 8, runSpacing: 8, children: [
                      HorizonInfoChip(
                          label: Text('الجلسات: ${sessions.length}')),
                      HorizonInfoChip(
                          label: Text(
                              'المكتملة: ${sessions.where((s) => s['done'] == true).length}')),
                      HorizonInfoChip(
                          label: Text(
                              'القادمة: ${StudyPlanner.upcoming(notificationOccurrences, now).length}')),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      IconButton(
                          tooltip: 'الشهر السابق',
                          onPressed: () => setState(() => selectedMonth =
                              DateTime(
                                  selectedMonth.year, selectedMonth.month - 1)),
                          icon: const Icon(Icons.chevron_right)),
                      Expanded(
                          child: Text(
                              '${selectedMonth.year} / ${selectedMonth.month}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleLarge)),
                      IconButton(
                          tooltip: 'الشهر التالي',
                          onPressed: () => setState(() => selectedMonth =
                              DateTime(
                                  selectedMonth.year, selectedMonth.month + 1)),
                          icon: const Icon(Icons.chevron_left)),
                      OutlinedButton(
                          onPressed: () => setState(() =>
                              selectedMonth = DateTime(now.year, now.month)),
                          child: const Text('اليوم')),
                    ]),
                  ])),
          const SizedBox(height: 14),
          const Text(
              'إشعارات Android المجدولة تعمل بعد منح الإذن والمزامنة. على الويب تبقى التذكيرات داخل التطبيق. لا توجد رسائل واتساب أو بريد إلكتروني.'),
          Text(notificationStatus),
          OutlinedButton.icon(
              onPressed: _syncNotifications,
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('تفعيل ومزامنة إشعارات الهاتف')),
          SwitchListTile(
              title: const Text('تفعيل تذكيرات الجلسات'),
              value: remindersEnabled,
              onChanged: (value) {
                setState(() => remindersEnabled = value);
                _saveSettings();
              }),
          HorizonPanel(
              child: HorizonListRow(
                  leading: const Icon(Icons.alarm_rounded),
                  title: const Text('موعد التذكير قبل الجلسة'),
                  subtitle: Text(minutesBefore == 0
                      ? 'عند بدء الجلسة'
                      : '${minutesBefore ~/ 60} ساعة و${minutesBefore % 60} دقيقة قبل الموعد'),
                  trailing: const Icon(Icons.tune_rounded),
                  onTap: _pickReminderLead)),
          const Divider(),
          const HorizonSectionHeader(
              title: 'مركز التحكم بالتنبيهات',
              icon: Icons.notifications_active_outlined),
          SwitchListTile(
              title: const Text('تنبيهات جلسات الدراسة على Android'),
              value: preferences['study'] == true,
              onChanged: (v) {
                setState(() => preferences['study'] = v);
                _saveSettings();
              }),
          SwitchListTile(
              title: const Text('تنبيهات المراجعة على Android'),
              subtitle: const Text(
                  'تُحسب من الأسئلة المستحقة؛ أعد المزامنة بعد المراجعة'),
              value: preferences['review'] == true,
              onChanged: (v) {
                setState(() => preferences['review'] = v);
                _saveSettings();
              }),
          SwitchListTile(
              title: const Text('تنبيهات الاختبارات على Android'),
              subtitle: const Text('حدد نوع الموعد «اختبار» عند إنشاء جلسة'),
              value: preferences['exam'] == true,
              onChanged: (v) {
                setState(() => preferences['exam'] = v);
                _saveSettings();
              }),
          HorizonListRow(
              title: const Text('وقت تذكير المراجعة اليومي'),
              subtitle: Text(NotificationPreferences.clock(
                  (preferences['reviewHour'] as int) * 60 +
                      (preferences['reviewMinute'] as int))),
              trailing: const Icon(Icons.access_time),
              onTap: () async {
                final picked = await horizonShowTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                        hour: preferences['reviewHour'] as int,
                        minute: preferences['reviewMinute'] as int));
                if (picked == null || !mounted) return;
                setState(() {
                  preferences['reviewHour'] = picked.hour;
                  preferences['reviewMinute'] = picked.minute;
                });
                await _saveSettings();
              }),
          SwitchListTile(
              title: const Text('ساعات الهدوء'),
              subtitle: const Text(
                  'تأجيل إشعار الدراسة إلى نهاية الهدوء؛ يُلغى إن انتهت الجلسة'),
              value: preferences['quietEnabled'] == true,
              onChanged: (v) {
                setState(() => preferences['quietEnabled'] = v);
                _saveSettings();
              }),
          if (preferences['quietEnabled'] == true) ...[
            HorizonListRow(
                title: const Text('بداية الهدوء'),
                subtitle: Text(NotificationPreferences.clock(
                    preferences['quietStart'] as int)),
                trailing: const Icon(Icons.schedule),
                onTap: () => _pickQuietTime('quietStart')),
            HorizonListRow(
                title: const Text('نهاية الهدوء'),
                subtitle: Text(NotificationPreferences.clock(
                    preferences['quietEnd'] as int)),
                trailing: const Icon(Icons.schedule),
                onTap: () => _pickQuietTime('quietEnd')),
          ],
          Builder(builder: (_) {
            try {
              final reviewAt = ReviewNotificationSchedule.next(
                  questions: widget.store.readRecords('stage3_questions'),
                  states: widget.store.readRecords(SpacedReview.key),
                  now: now,
                  preferences: preferences);
              return HorizonListRow(
                  leading: const Icon(Icons.auto_stories),
                  title: const Text('التذكير القادم للمراجعة'),
                  subtitle: Text(reviewAt == null
                      ? 'لا توجد مراجعات مجدولة'
                      : reviewAt.toString().substring(0, 16)));
            } catch (_) {
              return const HorizonListRow(
                  leading: Icon(Icons.warning_amber_rounded),
                  title: Text('تعذر قراءة بيانات المراجعة'),
                  subtitle: Text(
                      'بيانات المراجعة محفوظة؛ تحقق من سلامتها قبل المزامنة.'));
            }
          }),
          Text('الإشعارات القادمة المجدولة حسابياً',
              style: Theme.of(context).textTheme.titleMedium),
          for (final entry in (notificationOccurrences
              .map((s) => (
                    session: s,
                    when: ReminderSchedule.scheduledAt(s, minutesBefore, now,
                        preferences: preferences)
                  ))
              .where((entry) => remindersEnabled && entry.when != null)
              .toList()
            ..sort((a, b) => a.when!.compareTo(b.when!))))
            HorizonListRow(
                leading: const Icon(Icons.notifications_none),
                title: Text(entry.session['title'].toString()),
                subtitle:
                    Text(entry.when!.toLocal().toString().substring(0, 16))),
          const SizedBox(height: 12),
          HorizonSectionHeader(
              title: 'تنبيهات حالية (${due.length})',
              icon: Icons.notifications_outlined),
          if (due.isEmpty)
            const HorizonInlineEmpty('لا توجد جلسات تستدعي التذكير الآن.'),
          for (final item in due)
            HorizonListRow(
                leading: const Icon(Icons.notifications_active),
                title: Text(item['title'].toString()),
                subtitle: Text(
                    'الموعد: ${item['startsAt'].toString().replaceFirst('T', ' ').substring(0, 16)}')),
          const Divider(),
          const Divider(),
          const HorizonSectionHeader(
              title: 'إحصائيات الإنجاز', icon: Icons.bar_chart_rounded),
          HorizonListRow(
              title: const Text('آخر 7 أيام'),
              subtitle: Text(
                  'المكتملة: ${weekProgress['completed']} • الملغاة: ${weekProgress['cancelled']} • المتبقية: ${weekProgress['pending']}')),
          HorizonListRow(
              title: const Text('الشهر الحالي'),
              subtitle: Text(
                  'المكتملة: ${monthProgress['completed']} • الملغاة: ${monthProgress['cancelled']} • المتبقية: ${monthProgress['pending']}')),
          ExpansionTile(
              title:
                  Text('سجل المواعيد المكتملة والملغاة (${archived.length})'),
              subtitle: const Text('يمكن استعادة موعد واحد دون تغيير السلسلة'),
              children: archived.isEmpty
                  ? [const HorizonListRow(title: Text('لا توجد مواعيد مؤرشفة'))]
                  : archived
                      .take(100)
                      .map((item) => HorizonListRow(
                          title: Text(item['title']?.toString() ?? ''),
                          subtitle: Text(
                              '${item['startsAt'].toString().replaceFirst('T', ' ').substring(0, 16)} • ${item['done'] == true ? 'مكتمل' : 'ملغى'}'),
                          trailing: TextButton.icon(
                              onPressed: () => _restoreOccurrence(item),
                              icon: const Icon(Icons.restore),
                              label: const Text('استعادة'))))
                      .toList()),
          const HorizonSectionHeader(
              title: 'تقويم الأيام السبعة القادمة',
              icon: Icons.calendar_view_week_outlined),
          for (var offset = 0; offset < 7; offset++)
            Builder(builder: (_) {
              final day = DateTime(now.year, now.month, now.day + offset);
              final items = occurrences.where((s) {
                final d = StudyPlanner.parseTime(s['startsAt'])!;
                return d.year == day.year &&
                    d.month == day.month &&
                    d.day == day.day;
              }).toList();
              return HorizonPanel(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                      title: Text(
                          '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')} (${items.length})'),
                      children: items.isEmpty
                          ? [const HorizonListRow(title: Text('لا توجد جلسات'))]
                          : items.map(_occurrenceTile).toList()));
            }),
          Text(
              'الجلسات القادمة خلال 7 أيام: ${StudyPlanner.upcoming(notificationOccurrences, now).length}',
              style: Theme.of(context).textTheme.titleMedium),
          HorizonSectionHeader(
              title: 'إدارة الجلسات (${sorted.length} من ${sessions.length})',
              icon: Icons.view_agenda_outlined),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: calendarSearchController,
              onChanged: (value) => setState(() => calendarSearch = value),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'البحث في الجلسات والمواد والملاحظات',
                  border: OutlineInputBorder())),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AcademyDropdown<String>(
                value: calendarStatus,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('جميع الحالات')),
                  DropdownMenuItem(
                      value: 'pending', child: Text('قيد الانتظار')),
                  DropdownMenuItem(value: 'done', child: Text('المكتملة')),
                  DropdownMenuItem(value: 'cancelled', child: Text('الملغاة'))
                ],
                onChanged: (value) =>
                    setState(() => calendarStatus = value ?? 'all')),
            AcademyDropdown<String>(
                value: calendarPriority,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('جميع الأولويات')),
                  DropdownMenuItem(value: 'urgent', child: Text('عاجلة')),
                  DropdownMenuItem(value: 'high', child: Text('مرتفعة')),
                  DropdownMenuItem(value: 'normal', child: Text('عادية')),
                  DropdownMenuItem(value: 'low', child: Text('منخفضة'))
                ],
                onChanged: (value) =>
                    setState(() => calendarPriority = value ?? 'all')),
            AcademyDropdown<String>(
                value: calendarOrder,
                items: const [
                  DropdownMenuItem(value: 'date', child: Text('حسب التاريخ')),
                  DropdownMenuItem(
                      value: 'priority', child: Text('حسب الأولوية')),
                  DropdownMenuItem(value: 'title', child: Text('حسب الاسم'))
                ],
                onChanged: (value) =>
                    setState(() => calendarOrder = value ?? 'date')),
            TextButton.icon(
                onPressed: () => setState(() {
                      calendarSearchController.clear();
                      calendarSearch = '';
                      calendarStatus = 'all';
                      calendarPriority = 'all';
                      calendarOrder = 'date';
                    }),
                icon: const Icon(Icons.restart_alt),
                label: const Text('إعادة ضبط')),
          ]),
          if (sessions.isNotEmpty && sorted.isEmpty)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Text('لا توجد جلسات تطابق خيارات البحث والتصفية.')),
          if (sessions.isEmpty)
            const Text('ابدأ بإضافة جلسة مذاكرة مع تاريخ ووقت ومدة وأولوية.'),
          for (final item in sorted)
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: HorizonListRow(
                    leading: Checkbox(
                        value: item['done'] == true,
                        onChanged: error == null
                            ? (value) async {
                                final next = sessions
                                    .map((s) => s['id'] == item['id']
                                        ? {...s, 'done': value == true}
                                        : s)
                                    .toList();
                                await _saveSessions(next);
                              }
                            : null),
                    title: Text(item['title']?.toString() ?? ''),
                    subtitle: Text(
                        '${item['subject'] ?? ''} • ${item['startsAt'].toString().replaceFirst('T', ' ').substring(0, 16)} • ${StudyDuration.label(StudyDuration.seconds(item, minutesKey: 'durationMinutes'))} • ${item['priority']} • ${item['repeat'] ?? 'none'}'),
                    trailing: error == null
                        ? PopupMenuButton<String>(
                            constraints: const BoxConstraints(
                                minWidth: 210, maxWidth: 350, maxHeight: 430),
                            position: PopupMenuPosition.under,
                            onSelected: (choice) async {
                              final index = sessions
                                  .indexWhere((s) => s['id'] == item['id']);
                              if (index < 0) return;
                              if (choice == 'edit') {
                                await _edit(index);
                              }
                              if (choice == 'delete') {
                                if (!context.mounted) return;
                                final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (dialogContext) => AlertDialog(
                                            title: const Text('حذف الجلسة؟'),
                                            content: const Text(
                                                'سيتم حذف الجلسة من التقويم وإلغاء تنبيهاتها المحلية. لا يمكن التراجع عن الحذف.'),
                                            actions: [
                                              TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                          dialogContext, false),
                                                  child: const Text('إلغاء')),
                                              FilledButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                          dialogContext, true),
                                                  child: const Text('حذف'))
                                            ]));
                                if (confirmed != true || !mounted) return;
                                final next = [...sessions]..removeAt(index);
                                if (await _saveSessions(next)) {
                                  try {
                                    await LocalReminders.instance
                                        .cancelSession(item['id']);
                                  } catch (_) {
                                    if (mounted) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: Text(
                                                  'حُذفت الجلسة، لكن تعذر إلغاء تنبيهها المحلي.')));
                                    }
                                  }
                                }
                              }
                            },
                            itemBuilder: (_) => [
                                  AcademyPremiumMenu.action<String>('edit',
                                      'تعديل', Icons.edit_note_outlined),
                                  AcademyPremiumMenu.action<String>(
                                      'delete', 'حذف', Icons.delete_outline),
                                ])
                        : null)),
          const SizedBox(height: 72),
        ]));
  }
}
